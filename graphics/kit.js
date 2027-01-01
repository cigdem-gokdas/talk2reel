// Shared by the graphics. A page gives draw(t, d): t seconds since it appeared, d its whole length. Nothing else may move.
const E = x => { x = Math.min(1, Math.max(0, x)); return 1 - Math.pow(1 - x, 3) };            // comes to rest softly
const B = x => { x = Math.min(1, Math.max(0, x)); return 1 + 2.2 * Math.pow(x - 1, 3) + 1.2 * Math.pow(x - 1, 2) };   // a little too far and back
const el = (tag, name, text, into) => { const e = document.createElement(tag); e.className = name || ''; if (text != null) e.textContent = text; (into || stage).append(e); return e };
const lines = s => (s || '').split('\n').map(x => x.trim()).filter(Boolean);
const see = (e, k, y = 40) => { e.style.opacity = Math.min(1, k * 1.5); e.style.transform = `translateY(${(1 - k) * y}px)` };
const plate = place === 'card' || place === 'over', round = `calc(${corner} * var(--u))`;
// An over page covers the whole picture; `free` is the part of it beside the head and above the captions: [x, y, width, height].
const [fx, fy, fw, fh] = place === 'over' ? free : [0, 0, innerWidth, innerHeight], full = place === 'full';
document.head.insertAdjacentHTML('beforeend', `<style>
  * { box-sizing: border-box; margin: 0 }
  html { --u: ${Math.min(fw, fh * 1.9) / 100 * (wide ? (plate ? 1.15 : 1) : full ? 1.25 : 1)}px }
  body { height: 100vh; overflow: hidden; color: var(--ink); font: 800 calc(7 * var(--u))/1.15 var(--font); ${plate ? '' : 'background: var(--paper);'} }
  #room { position: absolute; left: ${fx}px; top: ${fy}px; width: ${fw}px; height: ${full ? fh * (wide ? .84 : .86) : fh}px; display: flex; justify-content: center; align-items: ${window.at === 'top' ? 'flex-start' : window.at === 'bottom' ? 'flex-end' : 'center'} }
  #stage { width: ${plate ? '100%' : '84%'}; ${plate && !bare ? `background: var(--paper); border-radius: ${round}; padding: calc(4.5 * var(--u)) calc(5 * var(--u));` : plate ? 'color: #fff; text-shadow: 0 0 .5em rgb(0 0 0 / .55), 0 .04em .12em rgb(0 0 0 / .6);' : ''} }
  .small { font-size: calc(5.8 * var(--u)); font-weight: 650 }
</style>`);
document.body.insertAdjacentHTML('beforeend', '<div id="room"><div id="stage"></div></div>');
// Long text gets smaller until it fits.
function fit() {
  const root = document.documentElement; let u = parseFloat(getComputedStyle(root).getPropertyValue('--u'));
  for (let i = 0; i < 24 && (stage.offsetHeight > (full ? fh * .78 : fh) || stage.scrollWidth > stage.clientWidth + 1); i++) root.style.setProperty('--u', (u *= .94) + 'px');
}
