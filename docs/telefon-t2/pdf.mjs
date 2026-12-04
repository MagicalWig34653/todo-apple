// Baut KONZEPT.pdf aus KONZEPT.md (kleiner Markdown-Umsetzer, Mermaid fest versioniert vom CDN).
//   node docs/telefon-t2/pdf.mjs
// Playwright kommt aus PW_ROOT (Standard: Web-Teil des Hauptrepos).
import { createRequire } from 'node:module';
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const pw = process.env.PW_ROOT ?? '/Users/linolaske/Development/PhpstormProjects/todo/web';
const { chromium } = createRequire(resolve(pw, 'package.json'))('playwright');

const texte = JSON.parse(readFileSync(resolve(here, 'skizzen/pdf/texte.json'), 'utf8'));
// Mac-Skizzen: im PDF hell und dunkel einzeln in voller Breite, Titel und „Hier prüfen“ als echte Schrift
// (das Bildpaar nebeneinander wäre auf A4 zu klein). Die PNG-Paare an der Karte bleiben unverändert.
const figure = (alt, src) => {
	const m = src.match(/^skizzen\/(.+)-mac\.png$/);
	if (!m || !existsSync(resolve(here, `skizzen/pdf/${m[1]}-mac-hell.png`))) return `<figure><img src="${src}" alt="${alt}"><figcaption>${alt}</figcaption></figure>`;
	const t = texte[m[1]];
	return `<figure class="mac"><div class="cap"><strong>${esc(t.title)} · Mac-App</strong><br><span class="hp">Hier prüfen:</span> ${esc(t.check)}</div>`
		+ `<div class="lbl">Hell</div><img src="skizzen/pdf/${m[1]}-mac-hell.png" alt="${alt}, hell">`
		+ `<div class="lbl">Dunkel</div><img src="skizzen/pdf/${m[1]}-mac-dunkel.png" alt="${alt}, dunkel"><figcaption>${alt}</figcaption></figure>`;
};
const esc = (t) => t.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
const inline = (t) => esc(t)
	.replace(/!\[([^\]]*)\]\(([^)]+)\)/g, (_, alt, src) => figure(alt, src))
	.replace(/`([^`]+)`/g, '<code>$1</code>')
	.replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>');

function md(src) {
	const L = src.split('\n');
	const out = [];
	let i = 0;
	while (i < L.length) {
		const l = L[i];
		if (/^```/.test(l)) {
			const lang = l.slice(3).trim(); const buf = [];
			for (i++; i < L.length && !/^```/.test(L[i]); i++) buf.push(L[i]);
			i++;
			out.push(lang === 'mermaid' ? `<div class="mermaid">${esc(buf.join('\n'))}</div><pre class="mm-src">${esc(buf.join('\n'))}</pre>` : `<pre>${esc(buf.join('\n'))}</pre>`);
			continue;
		}
		const h = l.match(/^(#{1,4}) (.*)$/);
		if (h) { out.push(`<h${h[1].length}>${inline(h[2])}</h${h[1].length}>`); i++; continue; }
		if (/^\|/.test(l)) {
			const rows = [];
			for (; i < L.length && /^\|/.test(L[i]); i++) rows.push(L[i]);
			const cells = (r) => r.replace(/^\||\|$/g, '').split('|').map((c) => c.trim());
			const head = cells(rows[0]);
			const body = rows.slice(2).map(cells);
			out.push(`<table><thead><tr>${head.map((c) => `<th>${inline(c)}</th>`).join('')}</tr></thead><tbody>${body.map((r) => `<tr>${r.map((c) => `<td>${inline(c)}</td>`).join('')}</tr>`).join('')}</tbody></table>`);
			continue;
		}
		if (/^\s*([-*]|\d+\.) /.test(l)) {
			// Listen mit Einrückung (2 Leerzeichen je Ebene)
			const stack = [];
			for (; i < L.length && /^\s*([-*]|\d+\.) /.test(L[i]); i++) {
				const m = L[i].match(/^(\s*)([-*]|\d+\.) (.*)$/);
				const depth = Math.floor(m[1].length / 2); const tag = /\d/.test(m[2]) ? 'ol' : 'ul';
				while (stack.length > depth + 1) out.push(`</li></${stack.pop()}>`);
				if (stack.length === depth + 1) out.push('</li>');
				else stack.push(tag), out.push(`<${tag}>`);
				out.push(`<li>${inline(m[3])}`);
			}
			while (stack.length) out.push(`</li></${stack.pop()}>`);
			continue;
		}
		if (l.trim() === '') { i++; continue; }
		if (l === '<div class="pb"></div>') { out.push(l); i++; continue; }
		const buf = [];
		for (; i < L.length && L[i].trim() !== '' && !/^(#|\||```|\s*([-*]|\d+\.) )/.test(L[i]); i++) buf.push(L[i]);
		const p = inline(buf.join(' '));
		out.push(p.startsWith('<figure>') ? p : `<p>${p}</p>`);
	}
	return out.join('\n');
}

const css = `
@page{size:A4;margin:16mm 15mm 18mm}
body{font-family:-apple-system,"Helvetica Neue",sans-serif;font-size:10pt;line-height:1.45;color:#1a1a1a}
h1{font-size:22pt;margin:0 0 8pt;color:#9B2C22}
h2{font-size:15pt;margin:18pt 0 6pt;border-bottom:1px solid #ddd;padding-bottom:3pt;break-after:avoid}
h3{font-size:12pt;margin:14pt 0 5pt;break-after:avoid}
h4{font-size:10.5pt;margin:10pt 0 4pt}
p{margin:4pt 0}
ul,ol{margin:3pt 0 5pt 16pt;padding:0}
li{margin:1.5pt 0}
table{border-collapse:collapse;width:100%;margin:6pt 0 8pt;font-size:8.6pt;break-inside:auto}
th,td{border:1px solid #d6d6d6;padding:3pt 5pt;vertical-align:top;text-align:left}
th{background:#f3f3f5}
tr{break-inside:avoid}
code{font-family:"SF Mono",Menlo,monospace;font-size:8.6pt;background:#f2f2f4;padding:0 2pt;border-radius:2pt}
pre{font-family:"SF Mono",Menlo,monospace;font-size:8pt;background:#f6f6f8;padding:6pt;border-radius:4pt;white-space:pre-wrap}
figure{margin:8pt 0 12pt;break-inside:avoid}
p:has(+ figure){break-after:avoid}
figure img{display:block;width:auto;max-width:100%;max-height:205mm;margin:0 auto;border:1px solid #ddd;border-radius:4pt}
figcaption{font-size:8.5pt;color:#666;margin-top:2pt}
figure.mac{break-before:page}
figure.mac .cap{font-size:10pt;margin-bottom:4pt;break-after:avoid}
figure.mac .hp{color:#9B2C22;font-weight:600}
figure.mac .lbl{font-size:8.5pt;font-weight:600;color:#555;text-transform:uppercase;letter-spacing:.5pt;margin:6pt 0 2pt;break-after:avoid}
figure.mac img{display:block;width:auto;max-width:100%;max-height:116mm;margin:0 auto}
.mermaid svg .nodeLabel,.mermaid svg .edgeLabel{font-size:13px}
.mermaid{margin:8pt 0;text-align:center;break-inside:avoid}
.mermaid svg{max-width:100%;height:auto;max-height:200mm}
.pb{break-before:page}
.mm-ok .mm-src{display:none}
.mm-fail .mermaid{display:none}
`;

// <!-- einfuegen: datei --> wird durch den Inhalt der Datei ersetzt (auf GitHub unsichtbar).
const src = readFileSync(resolve(here, 'KONZEPT.md'), 'utf8')
	.replace(/^<!-- einfuegen: (\S+) -->$/gm, (_, f) => readFileSync(resolve(here, f), 'utf8'))
	.replace(/^<!-- seitenumbruch -->$/gm, '<div class="pb"></div>');
const body = md(src);
const html = `<!doctype html><html lang="de"><head><meta charset="utf-8"><title>Telefon T2: Echtzeit-Gespräch</title><style>${css}</style>
<script src="https://cdn.jsdelivr.net/npm/mermaid@11.4.1/dist/mermaid.min.js"></script></head><body>${body}
<script>(async()=>{try{mermaid.initialize({startOnLoad:false,theme:'neutral',fontFamily:'-apple-system,Helvetica,sans-serif',themeVariables:{fontSize:'15px'},state:{useMaxWidth:true}});await mermaid.run({querySelector:'.mermaid'});document.body.classList.add('mm-ok')}catch(e){document.body.classList.add('mm-fail')}window.__done=true})()</script></body></html>`;
const file = resolve(here, '.konzept.html');
writeFileSync(file, html);

const browser = await chromium.launch();
const page = await browser.newPage();
await page.goto(pathToFileURL(file).href, { waitUntil: 'load' }).catch(() => {});
await page.waitForFunction(() => window.__done === true || typeof mermaid === 'undefined', null, { timeout: 20000 }).catch(() => {});
const state = await page.evaluate(() => (document.body.classList.contains('mm-ok') ? 'mermaid ok' : 'mermaid FEHLT (Quelltext gezeigt)'));
const broken = await page.evaluate(() => [...document.images].filter((i) => !i.complete || i.naturalWidth === 0).map((i) => i.getAttribute('src')));
if (broken.length) { await browser.close(); throw new Error(`fehlende Bilder: ${broken.join(', ')}`); }
const out = resolve(here, 'KONZEPT.pdf');
await page.pdf({
	path: out, format: 'A4', printBackground: true, displayHeaderFooter: true,
	headerTemplate: '<span></span>',
	footerTemplate: '<div style="font:7.5pt -apple-system,Helvetica,sans-serif;color:#666;width:100%;padding:0 15mm;display:flex;justify-content:space-between"><span>Todolino · Telefon T2: Echtzeit-Gespräch · Konzept · Stand 4.12.2026 · Karte 046BF783</span><span><span class="pageNumber"></span> / <span class="totalPages"></span></span></div>',
});
await browser.close();
console.log(out, '|', state);
