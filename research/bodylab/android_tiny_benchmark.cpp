#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <stdexcept>
#include <string>
#include <vector>

constexpr size_t V = 19347;
constexpr size_t FLOAT_BYTES = 1238296;
constexpr size_t TINY_BYTES = 387084;

std::vector<uint8_t> read_file(const std::string& path, size_t expected) {
    std::ifstream stream(path, std::ios::binary | std::ios::ate);
    if (!stream || static_cast<size_t>(stream.tellg()) != expected) throw std::runtime_error("bad file: " + path);
    stream.seekg(0);
    std::vector<uint8_t> data(expected);
    stream.read(reinterpret_cast<char*>(data.data()), expected);
    if (!stream) throw std::runtime_error("read failed: " + path);
    return data;
}

template<typename T> const T* at(const std::vector<uint8_t>& data, size_t offset) {
    return reinterpret_cast<const T*>(data.data() + offset);
}

__attribute__((noinline)) void infer_float(const float* input, const uint8_t* model, float* output) {
    const float* means = reinterpret_cast<const float*>(model);
    const float* stdev = reinterpret_cast<const float*>(model + 56);
    const float* intercept = reinterpret_cast<const float*>(model + 112);
    const float* coefficients = reinterpret_cast<const float*>(model + 77500);
    std::copy(intercept, intercept + V, output);
    for (size_t j = 0; j < 14; ++j) {
        const float z = (input[j] - means[j]) / stdev[j];
        const float* row = coefficients + j * V;
        for (size_t k = 0; k < V; ++k) output[k] += z * row[k];
    }
}

__attribute__((noinline)) void infer_tiny(const float* input, const uint8_t* model, float* output) {
    const float* means = reinterpret_cast<const float*>(model);
    const float* stdev = reinterpret_cast<const float*>(model + 56);
    const float* scales = reinterpret_cast<const float*>(model + 112);
    const int16_t* intercept = reinterpret_cast<const int16_t*>(model + 168);
    const int8_t* coefficients = reinterpret_cast<const int8_t*>(model + 38862);
    for (size_t k = 0; k < V; ++k) output[k] = intercept[k] * 0.0001f;
    for (size_t j = 0; j < 14; ++j) {
        const float z = (input[j] - means[j]) / stdev[j];
        const int8_t* row = coefficients + j * V;
        const float scale = scales[j];
        for (size_t k = 0; k < V; ++k) output[k] += z * (static_cast<float>(row[k]) * scale);
    }
}

uint64_t checksum(const std::vector<float>& values) {
    uint64_t hash = 1469598103934665603ULL;
    for (float value : values) {
        uint32_t bits;
        std::memcpy(&bits, &value, sizeof(bits));
        for (int i = 0; i < 4; ++i) {
            hash ^= (bits >> (i * 8)) & 255;
            hash *= 1099511628211ULL;
        }
    }
    return hash;
}

void write_output(const std::string& path, const std::vector<float>& values) {
    std::ofstream stream(path, std::ios::binary);
    stream.write(reinterpret_cast<const char*>(values.data()), values.size() * sizeof(float));
    if (!stream) throw std::runtime_error("output failed: " + path);
}

template<typename Fn>
std::vector<double> benchmark(Fn fn, const float* input, const uint8_t* model, std::vector<float>& output) {
    for (int i = 0; i < 30; ++i) fn(input, model, output.data());
    std::vector<double> microseconds;
    for (int i = 0; i < 500; ++i) {
        const auto start = std::chrono::steady_clock::now();
        fn(input, model, output.data());
        const auto end = std::chrono::steady_clock::now();
        microseconds.push_back(std::chrono::duration<double, std::micro>(end - start).count());
    }
    std::sort(microseconds.begin(), microseconds.end());
    return microseconds;
}

int main(int argc, char** argv) {
    if (argc != 5) {
        std::cerr << "usage: benchmark float.bin tiny.bin input.bin output_prefix\n";
        return 2;
    }
    try {
        const auto float_model = read_file(argv[1], FLOAT_BYTES);
        const auto tiny_model = read_file(argv[2], TINY_BYTES);
        const auto input = read_file(argv[3], 56);
        std::vector<float> float_output(V), tiny_output(V);
        const auto float_times = benchmark(infer_float, at<float>(input, 0), float_model.data(), float_output);
        const auto tiny_times = benchmark(infer_tiny, at<float>(input, 0), tiny_model.data(), tiny_output);
        double max_difference = 0;
        for (size_t k = 0; k < V; ++k) max_difference = std::max(max_difference, static_cast<double>(std::abs(float_output[k] - tiny_output[k])));
        const std::string prefix = argv[4];
        write_output(prefix + "_float.bin", float_output);
        write_output(prefix + "_tiny.bin", tiny_output);
        std::ofstream json(prefix + "_timing.json");
        json << std::setprecision(12);
        json << "{\n  \"status\": \"pass\",\n  \"warmup_calls\": 30,\n  \"timed_calls_each\": 500,\n";
        json << "  \"float_median_us\": " << float_times[250] << ",\n  \"float_p95_us\": " << float_times[474] << ",\n";
        json << "  \"tiny_median_us\": " << tiny_times[250] << ",\n  \"tiny_p95_us\": " << tiny_times[474] << ",\n";
        json << "  \"android_float_tiny_max_abs_m\": " << max_difference << ",\n";
        json << "  \"float_checksum_fnv1a\": \"" << std::hex << checksum(float_output) << "\",\n";
        json << "  \"tiny_checksum_fnv1a\": \"" << checksum(tiny_output) << std::dec << "\",\n";
        json << "  \"output_coordinates_each\": " << V << "\n}\n";
        std::cout << "pass float_median_us=" << float_times[250] << " tiny_median_us=" << tiny_times[250]
                  << " max_abs_m=" << max_difference << "\n";
        return 0;
    } catch (const std::exception& error) {
        std::cerr << error.what() << "\n";
        return 1;
    }
}
