// Ouvre la page et relève toutes les images qu'elle demande : node images.js <adresse> <sortie.json>
const {chromium} = require("playwright");
(async () => {
  const [, , adresse, sortie] = process.argv, vues = new Set(), b = await chromium.launch();
  await Promise.all([390, 1240].map(async width => {
    const p = await b.newPage({viewport: {width, height: 900}});
    p.on("request", r => { if (/^https:/.test(r.url())) vues.add(r.url()); });
    p.on("pageerror", e => { console.error("ERREUR", e.message); process.exitCode = 1; });
    await p.route(/^https:/, r => r.fulfill({status: 200, contentType: "image/svg+xml", body: "<svg xmlns='http://www.w3.org/2000/svg' width='16' height='9'/>"}));
    await p.goto(adresse); await p.waitForSelector("#onglets button");
    for (const nom of await p.evaluate(() => rubriques().map(o => o.nom))) {
      await p.evaluate(async nom => {
        aller(nom);
        for (const d of document.querySelectorAll("details")) { d.open = true; d.remplir?.(); }
        for (const i of document.images) i.loading = "eager";
        for (const m of document.querySelectorAll("#parties .ouvre")) { m.click(); for (const i of document.images) i.loading = "eager"; }
        await new Promise(ok => setTimeout(ok, 400));
      }, nom);
    }
    for (let n = 1; n <= await p.evaluate(() => rejouee.morts.length); n++) await p.evaluate(async n => { demo = n; await actualiser(); aller("parties"); for (const i of document.images) i.loading = "eager"; await new Promise(ok => setTimeout(ok, 250)); }, n);
  }));
  require("fs").writeFileSync(sortie, JSON.stringify([...vues].sort())); console.log(vues.size, "images"); await b.close();
})();
