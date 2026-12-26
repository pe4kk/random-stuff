@echo off
rem Lance une session et garde le journal dans donnees\journal.txt
cd /d "%~dp0"
if not exist donnees mkdir donnees
py -3 coach.py nourrir >> donnees\journal.txt 2>&1
