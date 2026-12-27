"""Transforme notes/regles/*.json en pages .md agréables à lire sur téléphone : python3 regles.py"""
import json

import coach
import compagnon
import moteur

DOSSIER = coach.ICI / "notes" / "regles"
MESURES = {
    "structures": "dégâts aux structures", "degats": "dégâts aux héros", "isolee": "morts seul en zone ennemie",
    "inferiorite": "morts en infériorité", "enchainee": "morts à peine revenu", "morts": "morts",
    "participation": "participation aux kills", "souls20": "souls à 20 min", "souls9": "souls à 9 min",
    "sbires9": "sbires tués à 9 min", "morts9": "morts avant 9 min"}


def page(titre, regles):
    lignes = [f"# {titre}", ""]
    for n, r in enumerate(regles, 1):
        lignes += [f"## {n}. {r['titre']}", "", r["quoi_faire"], ""]
        if r.get("details"):
            lignes += [f"**Détails :** {r['details']}", ""]
        lignes += [f"**Erreur fréquente :** {r['erreur']}", ""]
        if r.get("pour"):
            lignes += [f"**Corrige :** {', '.join(MESURES[k] for k in r['pour'])}", ""]
        lignes += [f"▶ [{s['titre'].replace('[', '(').replace(']', ')')}, {coach.horodatage(s['seconde'])}]"
                   f"(https://www.youtube.com/watch?v={s['video']}&t={s['seconde']}s)  " for s in r["sources"]] + [""]
    return "\n".join(lignes)


def ecrire(regles):
    """Un champ par ligne : les schémas restent lisibles et les différences aussi."""
    champs = lambda r: ",\n  ".join(f"{json.dumps(k)}: {json.dumps(v, ensure_ascii=False)}" for k, v in r.items())
    return "[\n" + ",\n".join(f" {{\n  {champs(r)}\n }}" for r in regles) + "\n]\n"


if __name__ == "__main__":
    coach.sorties_utf8()
    heros = coach.lire_toml(coach.ICI / "config.toml")["heros"]
    for o in compagnon.onglets(DOSSIER, heros):
        fichier = DOSSIER / f"{o['nom']}.json"
        regles = compagnon.regles_valides(fichier.read_bytes())  # une erreur arrête tout avant publication
        brutes = json.loads(fichier.read_text(encoding="utf-8"))
        for r in brutes:
            if "quand" in r:
                moteur.verifier(r["quand"])
        fichier.write_text(ecrire(brutes), encoding="utf-8")
        fichier.with_suffix(".md").write_text(page(o["titre"], regles), encoding="utf-8")
        print(f"{o['titre']} : {len(regles)} conseils")
