const fs = require('fs');
const vm = require('vm');
const path = require('path');
const crypto = require('crypto');

const root = path.resolve(__dirname, '../..');
const htmlPath = path.join(root, '.tools/bodylab/shape-lab.html');
const jsPath = path.join(root, '.tools/bodylab/shape_lab_extracted.js');
const htmlHash = crypto.createHash('sha256').update(fs.readFileSync(htmlPath)).digest('hex');

class Element {
  constructor(tag) {
    this.tag = tag; this.children = []; this.value = ''; this.textContent = '';
    this.validity = {valid: true}; this.clientWidth = 60; this.clientHeight = 40;
  }
  appendChild(child) { this.children.push(child); return child; }
  add(option) { this.children.push(option); }
  setAttribute(name, value) { this[name] = String(value); }
  setPointerCapture() {}
  hasPointerCapture() { return false; }
}
const selectors = new Map();
for (const selector of ['#faces', '#time', '#flag', '#preset', '#sliders', '#reset', '#info', '#view', 'nav']) {
  selectors.set(selector, new Element(selector));
}
const canvas = new Element('canvas');
canvas.width = 60; canvas.height = 40;
const context2d = {
  createImageData: (w, h) => ({data: new Uint8ClampedArray(w * h * 4)}),
  putImageData() {}, fillRect() {}, fillText() {},
};
canvas.getContext = () => context2d;
selectors.set('canvas', canvas);
const document = {
  querySelector: selector => selectors.get(selector),
  querySelectorAll: selector => selector === 'nav button' ? selectors.get('nav').children : [],
  createElement: tag => new Element(tag),
};
const sandbox = {
  document, console, performance, Float32Array, Uint16Array, Uint8ClampedArray, Math, Array,
  Option: class { constructor(label, value) { this.label = label; this.value = value; } },
  requestAnimationFrame: callback => { callback(); return 1; }, cancelAnimationFrame() {},
  atob, window: null,
};
sandbox.window = sandbox;
vm.createContext(sandbox);
const smoke = `
if (inputs.length !== 14 || inputs.some(pair => pair.length !== 2)) throw new Error('14 control pairs missing');
if (tris.length !== 12894 * 3 || verts.length !== 6449 * 3) throw new Error('model dimensions wrong');
const initial = values.slice();
$('#preset').onchange({target: {value: '2'}});
if (values.some((value, i) => value !== profiles[2][1][i])) throw new Error('preset failed');
const side = document.querySelectorAll('nav button').find(button => +button.value === 90);
if (!side) throw new Error('side button missing');
side.onclick();
if (angle !== 90 || $('#view').textContent !== '90°') throw new Error('side view failed');
inputs[0][0].value = '170'; inputs[0][0].oninput();
if (values[0] !== 170) throw new Error('slider input failed');
if (!verts.every(Number.isFinite) || !normal.every(Number.isFinite)) throw new Error('nonfinite output');
globalThis.smokeResult = {
  status: 'pass', control_pairs: inputs.length, preset_count: profiles.length,
  preset_changed: true, slider_changed: true, side_view_degrees: angle,
  vertices: verts.length / 3, triangles: tris.length / 3,
  finite_vertices_and_normals: true, rendering: 'stub canvas; no visual claim'
};
`;
vm.runInContext(fs.readFileSync(jsPath, 'utf8') + smoke, sandbox, {timeout: 30000});
const result = sandbox.smokeResult;
result.javascript_syntax = 'pass';
result.html_sha256 = htmlHash;
result.html_unchanged = crypto.createHash('sha256').update(fs.readFileSync(htmlPath)).digest('hex') === htmlHash;
fs.writeFileSync(path.join(root, 'research/bodylab/shape_lab_smoke.json'), JSON.stringify(result, null, 2));
console.log(JSON.stringify(result, null, 2));
