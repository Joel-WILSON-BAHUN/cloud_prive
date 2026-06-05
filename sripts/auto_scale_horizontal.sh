#!/bin/bash
# auto_scale_horizontal.sh
# Surveillance et scaling horizontal (clone) basé sur la charge CPU

# Configuration
SOURCE_CT_ID=200                # ID du conteneur template ou source
MAX_CLONES=3                    # Nombre maximum de clones autorisés
CPU_THRESHOLD=80                # Seuil de charge CPU en pourcentage
POOL_NAME="POOL_TENANT1"        # Pool Proxmox où ajouter les clones
BASE_NAME="ct-scaled"           # Préfixe pour le hostname des clones

# Fichier pour compter les clones actifs
COUNT_FILE="/tmp/clone_count_${SOURCE_CT_ID}.txt"

# Fonction pour obtenir la charge CPU moyenne sur 1 minute d'un conteneur
get_cpu_usage() {
    local ctid=$1
    # Utilisation de pct status + parsing ou API pvesh
    # Exemple avec pvesh : charge CPU en pourcentage (0-100)
    pvesh get /nodes/localhost/lxc/${ctid}/status/current --output-format json | jq '.cpu'
}

# Fonction pour compter les clones actifs dérivés du conteneur source
count_active_clones() {
    # Recherche les conteneurs dont le hostname commence par BASE_NAME
    pct list | awk -v base="$BASE_NAME" '$2 ~ "^"base {print $1}' | wc -l
}

# Initialisation du compteur
if [ ! -f "$COUNT_FILE" ]; then
    echo "0" > "$COUNT_FILE"
fi

CURRENT_CLONES=$(cat "$COUNT_FILE")
ACTIVE_CLONES=$(count_active_clones)

# Mettre à jour le compteur si des clones ont été supprimés manuellement
if [ "$ACTIVE_CLONES" -lt "$CURRENT_CLONES" ]; then
    echo "$ACTIVE_CLONES" > "$COUNT_FILE"
    CURRENT_CLONES=$ACTIVE_CLONES
fi

# Récupérer la charge CPU du conteneur source
CPU_USAGE=$(get_cpu_usage $SOURCE_CT_ID)
if [ -z "$CPU_USAGE" ]; then
    echo "Erreur : impossible de récupérer la charge CPU du CT $SOURCE_CT_ID"
    exit 1
fi

# Arrondir à l'entier
CPU_USAGE=${CPU_USAGE%.*}

echo "$(date): Charge CPU du CT $SOURCE_CT_ID = $CPU_USAGE% | Clones actifs = $CURRENT_CLONES"

# Décision de scaling horizontal
if [ "$CPU_USAGE" -ge "$CPU_THRESHOLD" ] && [ "$CURRENT_CLONES" -lt "$MAX_CLONES" ]; then
    NEW_ID=$(pvesh get /cluster/nextid)
    NEW_HOSTNAME="${BASE_NAME}-${NEW_ID}"
    
    echo "Déclenchement du scale out : clonage du CT $SOURCE_CT_ID vers $NEW_ID ($NEW_HOSTNAME)"
    
    # Cloner le conteneur
    pct clone $SOURCE_CT_ID $NEW_ID --hostname $NEW_HOSTNAME --pool $POOL_NAME
    
    # Démarrer le nouveau conteneur
    pct start $NEW_ID
    
    # Incrémenter le compteur
    NEW_COUNT=$((CURRENT_CLONES + 1))
    echo "$NEW_COUNT" > "$COUNT_FILE"
    
    echo "$(date): Scale out effectué - Nouveau CT $NEW_ID créé. Total clones: $NEW_COUNT"
elif [ "$CPU_USAGE" -lt "20" ] && [ "$CURRENT_CLONES" -gt "0" ]; then
    # Optionnel : scale in si charge faible
    # Récupérer le dernier clone créé (le plus récent)
    LAST_CLONE=$(pct list | awk -v base="$BASE_NAME" '$2 ~ "^"base {print $1}' | tail -1)
    if [ -n "$LAST_CLONE" ]; then
        echo "Charge faible - Destruction du clone $LAST_CLONE"
        pct stop $LAST_CLONE
        pct destroy $LAST_CLONE
        NEW_COUNT=$((CURRENT_CLONES - 1))
        echo "$NEW_COUNT" > "$COUNT_FILE"
        echo "$(date): Scale in - CT $LAST_CLONE supprimé"
    fi
else
    echo "Aucune action nécessaire."
fi