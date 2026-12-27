"""Installe, met à jour ou retire Unlock. À lancer avec installer.bat.

Tout va dans C:\\Users\\<toi>\\DeadlockCoach :
  programme   remplacé à chaque mise à jour
  donnees     ta clé, tes règles et ton historique, jamais effacés par une mise à jour
"""
import io
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import urllib.request
import webbrowser
import zipfile
from pathlib import Path

import coach
import compagnon

NOM, ANCIEN_NOM = "Unlock", "Coach Deadlock"
RACINE = coach.DONNEES.parent  # garde son nom d'origine : la clé et l'historique y sont déjà
PROGRAMME = RACINE / "programme"
VERSION_EN_LIGNE = "https://github.com/pe4kk/unlock/archive/refs/heads/main.zip"
FICHIERS = ("*.py", "*.html", "*.toml", "*.md", "*.bat")


def anciens_dossiers():
    """Les copies téléchargées avant l'installation, où se trouvent déjà la clé et les règles."""
    dossiers = [coach.ICI]
    for depart in {Path.home() / "Downloads", *list(coach.ICI.parents)[1:3]}:
        for motif in ("unlock-main*", "unlock-main*/unlock-main*",
                      "random-stuff*/deadlock-coach", "random-stuff*/random-stuff*/deadlock-coach"):  # l'ancien dépôt
            dossiers += depart.glob(motif)
    return list(dict.fromkeys(dossiers))


def occupe():
    with socket.socket() as s:
        s.settimeout(1)
        return s.connect_ex(("127.0.0.1", compagnon.PORT)) == 0


def arreter():
    if not occupe():
        return
    print("Arrêt du compagnon en cours...")
    print("Si une ancienne fenêtre noire du compagnon est ouverte, ferme-la.")
    compagnon.ARRET.parent.mkdir(parents=True, exist_ok=True)
    compagnon.ARRET.write_text("")
    limite = time.time() + 90  # il peut être au milieu d'un téléchargement
    while occupe():
        if time.time() > limite:
            input("Ferme l'ancienne fenêtre noire du compagnon, puis appuie sur Entrée. ")
            limite = time.time() + 10
        time.sleep(1)


def demander_cle(config):
    """Demande la clé une seule fois et la teste vraiment avant de l'enregistrer."""
    cles = coach.lire_cles(coach.DONNEES)
    while True:
        if cles.get("gemini"):
            gemini = coach.Gemini(cles["gemini"], config["ia"]["modeles_commentaire"], 2, 60)
            try:
                gemini.json([{"text": "Réponds ok = true."}], coach.objet(ok={"type": "boolean"}))
                print("Clé Gemini : OK")
            except coach.CleRefusee as e:
                print(e)
                cles = {}
                continue
            except coach.Erreur as e:  # quota ou panne : la clé n'est pas en cause
                print(f"Clé Gemini enregistrée, mais pas encore vérifiée ({e})")
            coach.enregistrer_cles(cles)
            return
        print("\nIl me faut ta clé Gemini, gratuite. J'ouvre la page de Google : crée ou copie ta clé.")
        webbrowser.open("https://aistudio.google.com/apikey")
        cle = input("Colle ta clé ici (clic droit), puis Entrée. Entrée seule pour continuer sans : ").strip().strip('"')
        if not cle:
            print("Sans clé, tes statistiques marchent, mais pas les vidéos ni les commentaires.")
            return
        cles = {"gemini": cle}


def ps(texte):
    return "'" + str(texte).replace("'", "''") + "'"


def retirer_raccourcis(*noms):
    """Noms exacts seulement : « Unlock* » pourrait toucher un autre logiciel."""
    fichiers = ",".join(ps(nom + suite + ".lnk") for nom in noms
                        for suite in ("", " - mettre à jour", " - désinstaller"))
    return ("foreach ($d in 'Desktop','Startup','Programs') { foreach ($f in " + fichiers + ") { "
            "Remove-Item -LiteralPath (Join-Path ([Environment]::GetFolderPath($d)) $f) "
            "-ErrorAction SilentlyContinue } }\n")


def raccourcis(python):
    """Bureau, menu Démarrer et démarrage avec Windows."""
    liens = [("Desktop", NOM, python, "compagnon.py"),
             ("Startup", NOM, python, "compagnon.py --discret"),
             ("Programs", NOM, python, "compagnon.py"),
             ("Programs", NOM + " - mettre à jour", PROGRAMME / "mettre-a-jour.bat", ""),
             ("Programs", NOM + " - désinstaller", PROGRAMME / "desinstaller.bat", "")]
    script = "$ErrorActionPreference = 'Stop'; $w = New-Object -ComObject WScript.Shell\n"
    for dossier, nom, cible, options in liens:
        script += (f"$l = $w.CreateShortcut((Join-Path ([Environment]::GetFolderPath({ps(dossier)})) {ps(nom + '.lnk')}))\n"
                   f"$l.TargetPath = {ps(cible)}; $l.Arguments = {ps(options)}; "
                   f"$l.WorkingDirectory = {ps(PROGRAMME)}; $l.Save()\n")
    return script + retirer_raccourcis(ANCIEN_NOM)


def powershell(script):
    # Le fichier est en UTF-8 avec BOM : PowerShell 5 lit alors correctement les accents.
    with tempfile.TemporaryDirectory() as d:
        f = Path(d) / "raccourcis.ps1"
        f.write_text(script, encoding="utf-8-sig")
        return subprocess.run(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(f)]).returncode


def installer():
    print(f"Installation de {NOM}\n")
    arreter()
    coach.recuperer_ancienne_version(anciens_dossiers())
    if coach.ICI != PROGRAMME.resolve():
        PROGRAMME.mkdir(parents=True, exist_ok=True)
        for motif in FICHIERS:
            for f in coach.ICI.glob(motif):
                if not f.name.startswith("cles") or f.name == "cles.exemple.toml":
                    shutil.copy2(f, PROGRAMME / f.name)
        shutil.copytree(coach.ICI / "interface", PROGRAMME / "interface", dirs_exist_ok=True)
    config, _ = coach.lire_config()
    demander_cle(config)
    # L'ancienne version passait par une tâche planifiée : elle ferait double emploi.
    subprocess.run(["schtasks", "/Delete", "/TN", "DeadlockCoach", "/F"], capture_output=True)
    sans_fenetre = Path(sys.executable).with_name("pythonw.exe")
    python = sans_fenetre if sans_fenetre.exists() else Path(sys.executable)
    if powershell(raccourcis(python)):
        print("Les raccourcis n'ont pas pu être créés. Tu peux lancer le coach avec lancer.bat.")
    subprocess.Popen([str(python), str(PROGRAMME / "compagnon.py")], cwd=PROGRAMME)
    print("\nC'est installé. La page s'ouvre dans ton navigateur.\n"
          "Le coach se lancera tout seul avec Windows : tu n'as plus rien à faire, à part jouer.\n"
          f"Pour revoir la page : icône « {NOM} » sur ton bureau.")


def mettre_a_jour():
    print("Téléchargement de la dernière version...")
    with urllib.request.urlopen(VERSION_EN_LIGNE, timeout=120) as r:
        archive = zipfile.ZipFile(io.BytesIO(r.read()))
    with tempfile.TemporaryDirectory() as d:
        archive.extractall(d)
        nouveau = next(Path(d).glob("*/installation.py")).parent
        print("Vérification...")
        # Une version cassée ne remplace jamais celle qui marche.
        if subprocess.run([sys.executable, "-m", "unittest", "-q"], cwd=nouveau).returncode:
            raise coach.Erreur("La nouvelle version ne passe pas ses tests. Rien n'a été changé.")
        subprocess.run([sys.executable, "installation.py"], cwd=nouveau, check=True)


def desinstaller():
    arreter()
    powershell(retirer_raccourcis(NOM, ANCIEN_NOM))
    print(f"Le coach ne se lancera plus. Pour tout effacer, y compris ta clé et ton historique,\n"
          f"supprime le dossier {RACINE}")


if __name__ == "__main__":
    coach.sorties_utf8()
    if os.name != "nt":
        sys.exit("L'installation automatique est prévue pour Windows. Ailleurs : python compagnon.py")
    try:
        # Unlock a déménagé : ici, installer veut dire prendre la dernière version dans le nouveau dépôt.
        {"": mettre_a_jour, "maj": mettre_a_jour, "retirer": desinstaller}[sys.argv[1] if sys.argv[1:] else ""]()
    except (coach.Erreur, OSError, subprocess.SubprocessError, zipfile.BadZipFile) as e:
        sys.exit(f"Erreur : {e}")
