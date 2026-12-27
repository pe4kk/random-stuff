"""Prépare la version téléphone d'Unlock : la vraie page, avec ses données et ses images à côté.

python3 telephone/construire.py --public
python3 telephone/construire.py <données> <sortie>
<données> contient etat.json et direct.json (tes parties : jamais dans le dépôt) et popup.webp.
Les conseils sont relus dans notes/regles. Seuls les fichiers de <sortie> sont à publier.
"""
import concurrent.futures, functools, hashlib, http.server, io, json, os, re, shutil, subprocess, sys, tempfile, threading, urllib.request
from datetime import datetime
from pathlib import Path

ICI = Path(__file__).resolve().parent
RACINE = ICI.parent
sys.path.insert(0, str(RACINE))
RECHERCHE = ("Unlock, un coach pour le jeu Deadlock, en français. On y voit ses parties analysées, des conseils de lane, de macro et de combat "
             "illustrés sur la carte du jeu, une partie rejouée mort par mort et le journal des nouveautés. Page sombre aux accents dorés, "
             "pensée pour le téléphone.")


def page():
    t = (RACINE / "page.html").read_text("utf-8")
    t = re.sub(r"<title>.*?</title>", f'<title>Unlock</title>\n<meta name="claude:search" content="{RECHERCHE}">', t)
    t = t.replace("<!doctype html>", "<!DOCTYPE html>").replace('href="/"', 'href="#nouveautes"').replace("Connexion…", "Chargement…")
    t = t.replace('<link rel="stylesheet" href="/interface/page.css">', '<link rel="stylesheet" href="page.css">\n<link rel="stylesheet" href="nouveautes.css">')
    t = t.replace('<script src="/interface/schemas.js"></script>\n<script src="/interface/page.js"></script>',
                  "\n".join(f'<script src="{f}"></script>' for f in ("avant.js", "schemas.js", "page.js", "nouveautes.js")))
    assert "/interface/" not in t, "page.html a changé : adapter construire.py"
    return t


def publique():
    """index.html à la racine et telephone/public.json : la page que GitHub affiche à tout le monde."""
    onglets, cfg, vues, c = conseils()
    etat = {"message": "", "ia": "", "videos": "", "maj": "", "parties": [], "onglets": onglets, "images": {k: c.images.get(k, {}) for k in ("heros", "fonds", "cartes", "competences")}, "terrain": c.images.get("terrain"),
            "attendus": cfg["heros"][:1], "nombre": 0, "file": en_attente(cfg, vues), "profil": {}, "objectif": None, "dernier": None, "suivi": None,
            "direct": {"message": "", "partie": None, "morts": []}}
    (ICI / "public.json").write_text(json.dumps(etat, ensure_ascii=False), "utf-8")
    (ICI / "vide.json").write_text("{}\n", "utf-8")
    t = page().replace('<html lang="fr">', '<html lang="fr" data-publique>')
    t = re.sub(r'<meta name="claude:search"[^>]*>', '<meta name="description" content="Un coach gratuit pour Deadlock : conseils illustrés de lane, de macro et de combat, et une explication à chaque mort.">', t)
    for f in ("page.css", "schemas.js", "page.js"): t = t.replace(f'"{f}"', f'"interface/{f}"')
    for f in ("nouveautes.css", "avant.js", "nouveautes.js"): t = t.replace(f'"{f}"', f'"telephone/{f}"')
    (RACINE / "index.html").write_text(t, "utf-8")
    (RACINE / ".nojekyll").touch()


def conseils():
    import coach, compagnon
    cfg, _ = coach.lire_config()
    with tempfile.TemporaryDirectory() as d:
        c = compagnon.Compagnon(cfg, {}, compagnon.Memoire(Path(d) / "vide.db"), RACINE / "notes/regles")
        c.actualiser_images()
        vues = {s["video"] for f in (RACINE / "notes/regles").glob("*.json") for r in json.loads(f.read_text("utf-8")) for s in r["sources"]}
        return compagnon.onglets(RACINE / "notes/regles", cfg["heros"], c.images["objets"]), cfg, vues, c


def en_attente(cfg, vues):
    return len({re.search(r"v=([\w-]+)", v)[1] for v in str_videos(cfg)} - vues)


def une_image(adresse, dossier):
    from PIL import Image
    nom = hashlib.sha1(adresse.encode()).hexdigest()[:6]
    for deja in dossier.glob(f"{nom}.*"):
        return adresse, deja.name
    try:
        with urllib.request.urlopen(urllib.request.Request(adresse, headers={"User-Agent": "Unlock/1.0"}), timeout=30) as r:
            brut = r.read()
        if b"<svg" in brut[:600]:
            (dossier / f"{nom}.svg").write_bytes(brut)
            return adresse, f"{nom}.svg"
        i = Image.open(io.BytesIO(brut)); i = i.convert("RGBA" if "A" in i.getbands() or "transparency" in i.info else "RGB")
        i.thumbnail((1280, 1280)); i.save(dossier / f"{nom}.webp", quality=74, method=5)
        return adresse, f"{nom}.webp"
    except Exception as e:
        print("image absente :", adresse, e)
        return adresse, None


def servir(dossier):
    class Muet(http.server.SimpleHTTPRequestHandler):
        def log_message(self, *a): pass
    s = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Muet, directory=str(dossier)))
    threading.Thread(target=s.serve_forever, daemon=True).start()
    return s


def main(donnees, sortie):
    sortie.mkdir(parents=True, exist_ok=True); (sortie / "i").mkdir(exist_ok=True)
    onglets, cfg, vues, _ = conseils()
    etat = json.loads((donnees / "etat.json").read_text("utf-8"))
    dernier = datetime.fromtimestamp(max(p["date"] for p in etat["parties"]))
    mois = "janvier février mars avril mai juin juillet août septembre octobre novembre décembre".split()
    etat.update(onglets=onglets, message=f"Parties jusqu'au {dernier.day} {mois[dernier.month - 1]}", ia="", videos="", maj="", direct={"message": "", "partie": None, "morts": []})
    etat["attendus"] = [h for h in etat["attendus"] if h not in {o["titre"] for o in onglets}]
    journal = json.loads((ICI / "journal.json").read_text("utf-8"))
    journal["file"] = en_attente(cfg, vues)
    for nom, d in (("etat.json", etat), ("journal.json", journal), ("direct.json", json.loads((donnees / "direct.json").read_text("utf-8")))):
        (sortie / nom).write_text(json.dumps(d, ensure_ascii=False), "utf-8")
    (sortie / "index.html").write_text(page(), "utf-8")
    for f in [*(RACINE / "interface").glob("*.*"), ICI / "avant.js", ICI / "nouveautes.js", ICI / "nouveautes.css", donnees / "popup.webp"]:
        if f.exists(): shutil.copy(f, sortie / f.name)
    (sortie / "images.json").write_text("{}", "utf-8")
    s = servir(sortie); liste = sortie.parent / "adresses.json"
    subprocess.run(["node", str(ICI / "images.js"), f"http://127.0.0.1:{s.server_port}/", str(liste)], check=True, timeout=240)
    s.shutdown()
    with concurrent.futures.ThreadPoolExecutor(8) as ex:
        images = dict(ex.map(lambda u: une_image(u, sortie / "i"), json.loads(liste.read_text())))
    images = {k: v for k, v in images.items() if v}
    (sortie / "images.json").write_text(json.dumps(images), "utf-8")
    for f in (sortie / "i").iterdir():
        if f.name not in images.values(): f.unlink()
    fichiers = [f for f in sortie.rglob("*") if f.is_file()]
    print(len(fichiers), "fichiers,", round(sum(f.stat().st_size for f in fichiers) / 1e6, 1), "Mo")


def str_videos(d):
    """Les liens de la liste « videos » de config.toml, où qu'elle soit rangée."""
    for k, v in d.items():
        if k == "videos" and isinstance(v, list): return v
        if isinstance(v, dict) and (r := str_videos(v)): return r
    return []


if __name__ == "__main__":
    if sys.argv[1:] == ["--public"]: sys.exit(publique())
    main(Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve())
