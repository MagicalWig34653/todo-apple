// Prüft den Kontrast aller Textstellen und Symbole in den Skizzen (skizzen/html/*.html) nach WCAG 2.1.
//   node docs/telefon-t2/skizzen/kontrast.mjs            → Tabelle (Markdown) auf stdout, Exit 1 bei Verstoß
// Gerechnet wird mit der berechneten Farbe im Browser: Textfarbe samt Alpha und der Deckkraft aller Eltern,
// gemischt auf den ersten deckenden Hintergrund darunter. Text braucht 4,5 : 1 (ab 24 px oder 18,7 px fett 3 : 1),
// Symbole 3 : 1 (WCAG 1.4.11). Ausgegraute, nicht bedienbare Knöpfe (.rb.dis) sind nach WCAG ausgenommen und
// werden nur zur Information gezeigt. Die Beschriftung über den Geräten (.cap, .col h2, .slabel) gehört nicht zur App.
import { createRequire } from 'node:module';
import { readdirSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const pw = process.env.PW_ROOT ?? '/Users/linolaske/Development/PhpstormProjects/todo/web';
const { chromium } = createRequire(resolve(pw, 'package.json'))('playwright');
const dir = resolve(here, 'html');

const browser = await chromium.launch();
const page = await browser.newPage();
const rows = new Map();
for (const f of readdirSync(dir).filter((x) => x.endsWith('.html')).sort()) {
	await page.goto(pathToFileURL(resolve(dir, f)).href);
	const found = await page.evaluate(() => {
		const parse = (c) => { const m = c.match(/rgba?\(([^)]+)\)/); const v = m[1].split(',').map(Number); return [v[0], v[1], v[2], v[3] ?? 1]; };
		const mix = (a, b, t) => [0, 1, 2].map((k) => a[k] * t + b[k] * (1 - t));
		const lum = (c) => { const l = c.map((v) => { v /= 255; return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4; }); return 0.2126 * l[0] + 0.7152 * l[1] + 0.0722 * l[2]; };
		const ratio = (a, b) => { const [x, y] = [lum(a), lum(b)].sort((p, q) => q - p); return (x + 0.05) / (y + 0.05); };
		// Hintergrund: von innen nach außen alle Ebenen sammeln, dann von außen nach innen mischen.
		const bgOf = (el) => {
			const layers = [];
			for (let e = el; e; e = e.parentElement) {
				const c = parse(getComputedStyle(e).backgroundColor);
				if (c[3] > 0) { layers.push(c); if (c[3] === 1) break; }
			}
			let acc = [255, 255, 255];
			for (const c of layers.reverse()) acc = mix(c, acc, c[3]);
			return acc;
		};
		const opac = (el) => { let o = 1; for (let e = el; e; e = e.parentElement) o *= Number(getComputedStyle(e).opacity); return o; };
		const label = (el) => {
			const parts = [];
			for (let e = el; e && !e.classList.contains('phone') && !e.classList.contains('mac') && !e.classList.contains('snip'); e = e.parentElement) {
				const c = [...e.classList].filter((x) => x !== 'i').join('.');
				parts.unshift(e.tagName.toLowerCase() === 'svg' ? 'Symbol' : (c ? '.' + c : e.tagName.toLowerCase()));
			}
			return parts.slice(-3).join(' ');
		};
		const out = [];
		for (const root of document.querySelectorAll('.phone, .mac, .snip')) {
			const theme = root.classList.contains('dark') ? 'dunkel' : 'hell';
			for (const el of root.querySelectorAll('*')) {
				if (el.closest('.dimmer')) continue;
				const st = getComputedStyle(el);
				if (st.visibility === 'hidden' || st.display === 'none') continue;
				const isSvg = el.tagName.toLowerCase() === 'svg';
				const text = isSvg ? '' : [...el.childNodes].filter((n) => n.nodeType === 3).map((n) => n.textContent).join('').trim();
				if (!isSvg && !text) continue;
				if (el.closest('.bat')) continue;
				const bg = bgOf(isSvg ? el.parentElement : el);
				const fg = parse(st.color);
				const o = opac(el) * fg[3];
				const eff = mix(fg, bg, o);
				const size = parseFloat(st.fontSize); const bold = Number(st.fontWeight) >= 700;
				const large = size >= 24 || (size >= 18.66 && bold);
				const exempt = !!el.closest('.rb.dis');
				const need = isSvg ? 3 : large ? 3 : 4.5;
				out.push({ theme, what: label(el), text: isSvg ? '(Symbol)' : text.slice(0, 40), size, opacity: Math.round(o * 100) / 100, ratio: Math.round(ratio(eff, bg) * 100) / 100, need, exempt });
			}
		}
		return out;
	});
	for (const r of found) {
		// Je Stelle (Selektor und Art) der schwächste Wert, getrennt nach hell und dunkel.
		const key = `${r.what}|${r.text === '(Symbol)' ? 'S' : 'T'}|${r.exempt}`;
		const row = rows.get(key) ?? { what: r.what, kind: r.text === '(Symbol)' ? 'Symbol' : 'Text', need: r.need, exempt: r.exempt, samples: new Set(), size: r.size, opacity: r.opacity };
		if (r.text !== '(Symbol)' && row.samples.size < 2) row.samples.add(r.text);
		row.need = Math.min(row.need, r.need);
		row.opacity = Math.min(row.opacity, r.opacity);
		const prev = row[r.theme];
		if (!prev || r.ratio < prev.ratio) row[r.theme] = { ratio: r.ratio, file: f.replace('.html', '') };
		rows.set(key, row);
	}
}
await browser.close();

const minOf = (r) => Math.min(r.hell?.ratio ?? 99, r.dunkel?.ratio ?? 99);
const all = [...rows.values()].sort((a, b) => minOf(a) - minOf(b));
const bad = all.filter((r) => !r.exempt && minOf(r) < r.need);
const fmt = (n) => (n === undefined ? '–' : n.toFixed(2).replace('.', ','));
const files = readdirSync(dir).filter((x) => x.endsWith('.html')).length;
console.log(`Geprüft: ${all.length} Stellen (Text und Symbole) in ${files} Skizzen, jeweils hell und dunkel. Unter der Grenze: ${bad.length}.`);
console.log('\n| Stelle | Art | Beispiel | Größe | Deckkraft | hell | dunkel | nötig | schwächste Skizze |\n|---|---|---|---|---|---|---|---|---|');
for (const r of all) {
	const weak = (r.hell?.ratio ?? 99) <= (r.dunkel?.ratio ?? 99) ? r.hell : r.dunkel;
	console.log(`| \`${r.what}\` | ${r.kind}${r.exempt ? ', inaktiv (ausgenommen)' : ''} | ${[...r.samples].join(' / ').replace(/\|/g, '/') || '–'} | ${r.size} px | ${String(r.opacity).replace('.', ',')} | ${fmt(r.hell?.ratio)} | ${fmt(r.dunkel?.ratio)} | ${fmt(r.need)} | ${weak.file} |`);
}
if (bad.length) process.exitCode = 1;
