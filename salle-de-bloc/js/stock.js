// Les salles enregistrées dans ce navigateur. Si le stockage est refusé, on garde tout en mémoire.
const memoire = new Map();
let marche = true;
try { localStorage.setItem('sdb-test', '1'); localStorage.removeItem('sdb-test'); } catch { marche = false; }
const lis = k => { try { return marche ? localStorage.getItem(k) : memoire.get(k) ?? null; } catch { return null; } };
const ecris = (k, v) => { if (!marche) { memoire.set(k, v); return false; } try { localStorage.setItem(k, v); return true; } catch { return false; } };
const json = (k, d) => { try { return JSON.parse(lis(k)) ?? d; } catch { return d; } };

export const liste = () => { const l = json('sdb-liste', []); return Array.isArray(l) ? l.filter(x => x && /^\w+$/.test(x.id)) : []; };
export const charge = id => lis('sdb-s-' + id);
export const courante = () => lis('sdb-courante');
export const ouvre = id => ecris('sdb-courante', id);
export function sauve(id, nom, texte) {
  const ok = ecris('sdb-s-' + id, texte), l = liste().filter(x => x.id !== id); l.unshift({ id, nom, maj: Date.now() }); return ecris('sdb-liste', JSON.stringify(l)) && ok;
}
export function supprime(id) { ecris('sdb-liste', JSON.stringify(liste().filter(x => x.id !== id))); try { localStorage.removeItem('sdb-s-' + id); } catch { /* rien */ } memoire.delete('sdb-s-' + id); }
export const ancienne = () => lis('salle-de-bloc-1'); // format de la première version, une seule salle
export const prefs = () => ({ taille: 175, inserts: true, mesures: true, ...json('sdb-prefs', {}) });
export const gardePrefs = p => ecris('sdb-prefs', JSON.stringify(p));

// Code de partage : compressé quand le navigateur sait le faire.
const flux = async (o, f) => new Uint8Array(await new Response(new Blob([o]).stream().pipeThrough(f)).arrayBuffer());
export async function encode(t) {
  if (!self.CompressionStream) return t;
  const o = await flux(t, new CompressionStream('deflate-raw')); let s = ''; for (let i = 0; i < o.length; i += 8192) s += String.fromCharCode(...o.subarray(i, i + 8192)); return 'SDB2.' + btoa(s);
}
export async function decode(t) {
  t = t.trim(); if (!t.startsWith('SDB2.')) return t;
  return new TextDecoder().decode(await flux(Uint8Array.from(atob(t.slice(5).replace(/\s/g, '')), c => c.charCodeAt(0)), new DecompressionStream('deflate-raw')));
}
