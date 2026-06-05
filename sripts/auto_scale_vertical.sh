#!/bin/bash
# auto_scale_vertical.sh
# Ajustement vertical des ressources (RAM / CPU) en fonction de l'usage réel

# Configuration
CT_ID=101                       # ID du conteneur à superviser
MEM_THRESHOLD_UP=85             # Seuil haut de RAM (%) pour augmenter
MEM_THRESHOLD_DOWN=30           # Seuil bas de RAM (%) pour réduire
CPU_THRESHOLD_UP=80             # Seuil haut de CPU (%) pour augmenter cœurs
CPU_THRESHOLD_DOWN=20           # Seuil bas de CPU (%) pour réduire cœurs

MEM_STEP_MB=256                 # Incrément/décrément de RAM (Mo)
MIN_MEM_MB=512                  # RAM minimale (Mo)
MAX_MEM_MB=4096                 # RAM maximale (Mo)
MIN_CORES=1
MAX_CORES=4

# Fichier de statut pour éviter les changements trop fréquents
LAST_CHANGE_FILE="/tmp/last_vertical_scale_${CT_ID}.txt"

# Récupérer les ressources actuelles
current_mem=$(pct config $CT_ID | grep memory: | awk '{print $2}')            # en Mo
current_cores=$(pct config $CT_ID | grep cores: | awk '{print $2}')

# Fonction pour obtenir l'utilisation mémoire en pourcentage
get_mem_usage() {
    local ctid=$1
    # Utilisation via pct enter + free, ou via API
    mem_used=$(pct exec $ctid -- bash -c "free | awk '/^Mem:/ {printf \"%.0f\", \$3/\$2 * 100}'")
    echo "$mem_used"
}

# Fonction pour obtenir l'utilisation CPU (moyenne sur 1 min)
get_cpu_usage() {
    local ctid=$1
    # Utilisation de l'API pvesh
    pvesh get /nodes/localhost/lxc/${ctid}/status/current --output-format json | jq '.cpu'
}

# Vérifier délai depuis dernier changement (au moins 5 minutes)
if [ -f "$LAST_CHANGE_FILE" ]; then
    last_change=$(cat "$LAST_CHANGE_FILE")
    now=$(date +%s)
    if [ $((now - last_change)) -lt 300 ]; then
        echo "$(date): Dernier changement il y a moins de 5 minutes, on attend."
        exit 0
    fi
fi

MEM_USAGE=$(get_mem_usage $CT_ID)
CPU_USAGE=$(get_cpu_usage $CT_ID)
CPU_USAGE=${CPU_USAGE%.*}   # Arrondir

echo "$(date): CT $CT_ID - RAM: ${MEM_USAGE}% | CPU: ${CPU_USAGE}%"

changed=0

# Ajustement RAM
if [ "$MEM_USAGE" -ge "$MEM_THRESHOLD_UP" ] && [ "$current_mem" -lt "$MAX_MEM_MB" ]; then
    new_mem=$((current_mem + MEM_STEP_MB))
    [ $new_mem -gt $MAX_MEM_MB ] && new_mem=$MAX_MEM_MB
    echo "Augmentation RAM : $current_mem Mo → $new_mem Mo"
    pct set $CT_ID --memory $new_mem
    changed=1
elif [ "$MEM_USAGE" -le "$MEM_THRESHOLD_DOWN" ] && [ "$current_mem" -gt "$MIN_MEM_MB" ]; then
    new_mem=$((current_mem - MEM_STEP_MB))
    [ $new_mem -lt $MIN_MEM_MB ] && new_mem=$MIN_MEM_MB
    echo "Réduction RAM : $current_mem Mo → $new_mem Mo"
    pct set $CT_ID --memory $new_mem
    changed=1
fi

# Ajustement CPU (cœurs)
if [ "$CPU_USAGE" -ge "$CPU_THRESHOLD_UP" ] && [ "$current_cores" -lt "$MAX_CORES" ]; then
    new_cores=$((current_cores + 1))
    echo "Augmentation CPU : $current_cores → $new_cores cœurs"
    pct set $CT_ID --cores $new_cores
    changed=1
elif [ "$CPU_USAGE" -le "$CPU_THRESHOLD_DOWN" ] && [ "$current_cores" -gt "$MIN_CORES" ]; then
    new_cores=$((current_cores - 1))
    echo "Réduction CPU : $current_cores → $new_cores cœurs"
    pct set $CT_ID --cores $new_cores
    changed=1
fi

# Enregistrer l'heure du changement
if [ $changed -eq 1 ]; then
    date +%s > "$LAST_CHANGE_FILE"
    echo "$(date): Changement vertical appliqué sur CT $CT_ID"
else
    echo "Aucun ajustement vertical nécessaire."
fi