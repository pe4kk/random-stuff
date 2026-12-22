# à charger par les autres scripts. GODOT = chemin de Godot 4.5+ ; JEU = dossier du jeu (celui-ci par défaut)
T=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); JEU=${JEU:-$(dirname "$T")}; GODOT=${GODOT:-godot}
[ -f /usr/share/vulkan/icd.d/lvp_icd.json ] && export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json
ecran(){ timeout 200 xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" --path "$JEU" --rendering-driver vulkan --windowed --resolution 1280x720 "$@" 2>&1; }
