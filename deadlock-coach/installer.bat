@echo off
rem Programme nourrir.bat tous les jours a 12:10. Si le PC est eteint, rattrapage au demarrage suivant.
set "COACH=%~dp0nourrir.bat"
powershell -NoProfile -Command "$a = New-ScheduledTaskAction -Execute $env:COACH; $t = New-ScheduledTaskTrigger -Daily -At 12:10; $s = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries; Register-ScheduledTask -TaskName DeadlockCoach -Action $a -Trigger $t -Settings $s -Force"
pause
