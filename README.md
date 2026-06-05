# Cloud Prive Open Source avec Proxmox VE, Coolify, Nextcloud et TaskManager Pro

> **Infrastructure as a Service (IaaS) + Platform as a Service (PaaS) + Software as a Service (SaaS)**  
> Implémentation complète d'un cloud privé sur une seule machine physique avec Proxmox VE 9.1.

Ce projet présente la conception et la mise en œuvre d'un cloud privé souverain, multi-tenant et scalable. Ce travail pratique a été réalisé dans le cadre du cours de Cloud Computing (INGC2) à l'Institut Africain d'Informatique (IAI) de Libreville. L'objectif est de démontrer la viabilité technique du déploiement des trois couches fondamentales du cloud en s'appuyant exclusivement sur des technologies open-source.

---

## Table des matieres

- [Apercu de l'architecture](#apercu-de-larchitecture)
- [Technologies utilisees](#technologies-utilisees)
- [Prerequis materiel et logiciel](#prerequis-materiel-et-logiciel)
- [Structure du depot](#structure-du-depot)
- [Installation et deploiement](#installation-et-deploiement)
  - [1. Couche IaaS – Proxmox VE](#1-couche-iaas--proxmox-ve)
  - [2. Couche PaaS – Coolify](#2-couche-paas--coolify)
  - [3. Couche SaaS – Applications deployees](#3-couche-saas--applications-deployees)
- [Fonctionnalites cles](#fonctionnalites-cles)
- [Ameliorations possibles](#ameliorations-possibles)
- [Auteurs](#auteurs)

---

## Apercu de l'architecture

Le système reproduit l'intégralité du modèle de services cloud sur un hôte physique unique (environnement virtualisé via VirtualBox hébergeant Proxmox VE) :

```
┌─────────────────────────────────────────────────────────┐
│                    MACHINE PHYSIQUE                      │
│  ┌───────────────────────────────────────────────────┐  │
│  │            VM VirtualBox – Proxmox VE 9.1          │  │
│  │  ┌──────────┐  ┌──────────┐  ┌──────────────┐    │  │
│  │  │   IaaS   │  │   PaaS   │  │     SaaS     │    │  │
│  │  │ LXC CTs  │  │  Docker  │  │  Nextcloud   │    │  │
│  │  │(CT101-103)│  │ Coolify  │  │ TaskManager  │    │  │
│  │  └──────────┘  └──────────┘  │     Pro      │    │  │
│  │                               └──────────────┘    │  │
│  │        Réseau vmbr0 · LVM-Thin · KVM + LXC        │  │
│  └───────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────┘
```

- **IaaS (Infrastructure as a Service)** : Allocation de conteneurs Linux (LXC) isolés pour assurer le multi-tenant, gestion du cycle de vie des ressources, mécanismes de mise à l'échelle (scaling) horizontale et verticale, et gestion des gabarits (templates) de systèmes d'exploitation.
- **PaaS (Platform as a Service)** : Instance Coolify s'exécutant sur Docker Engine, permettant le déploiement automatisé d'applications, la gestion automatique des certificats SSL (Traefik) et l'intégration de pipelines de déploiement continu (CI/CD via Webhooks Git).
- **SaaS (Software as a Service)** : Mise à disposition d'applications métiers prêtes à l'emploi, accessibles via un navigateur web sans aucune installation locale :
  - **Nextcloud** : Plateforme de productivité pour le stockage, le partage de fichiers et la collaboration.
  - **TaskManager Pro** : Application web de gestion de projets et de tâches d'équipe.

---

## Technologies utilisees

| Couche fonctionnelle | Technologie implémentée |
|---|---|
| Hyperviseur / Virtualisation | Proxmox VE 9.1 (KVM + LXC), VirtualBox (Support VT-x imbriqué) |
| Gestion IaaS | Conteneurs LXC, Stockage LVM-Thin, Pont réseau Linux (vmbr0), pveum, ACL |
| Moteur PaaS | Docker Engine, Coolify v4.0, Traefik, Redis, PostgreSQL |
| Solutions SaaS | Nextcloud, Framework Django (TaskManager Pro), Serveur HTTP Nginx, Gunicorn |
| Automatisation et Scripts | Scripts Bash, Planificateur Cron, API native `pvesh` / `pct` |

---

## Prerequis materiel et logiciel

- **Processeur** : Processeur compatible avec la virtualisation matérielle (VT-x/AMD-V) avec l'option de virtualisation imbriquée (nested virtualization) impérativement activée.
- **Mémoire Vive (RAM)** : 8 Go au minimum (16 Go hautement recommandés pour garantir la fluidité des services cumulés).
- **Espace de stockage** : 60 Go d'espace disque disponible (de préférence sur SSD).
- **Logiciels requis** : Oracle VirtualBox (version supérieure ou égale à 6.1) et un navigateur web moderne.
- **Configuration Réseau** : Interface réseau en mode accès ponté (Bridged) afin de permettre aux conteneurs de l'infrastructure d'obtenir une adresse IP propre et routable sur le réseau local (LAN).

> **Remarque importante :** Pour activer la virtualisation imbriquée sous VirtualBox, accédez aux Paramètres de la VM -> Système -> Processeur -> Cochez l'option "Activer VT-x/AMD-V imbriqué".

---

## Structure du depot

```
.
├── README.md                                   # Présent document d'orientation
├── Rapport_Cloud_Computing_Proxmox_v1.docx     # Rapport de projet détaillé en français
└── scripts/                                    # Outils d'automatisation et d'auto-scaling
    ├── auto_scale_horizontal.sh                # Script de mise à l'échelle horizontale (clonage LXC)
    └── auto_scale_vertical.sh                  # Script d'ajustement dynamique des ressources (CPU/RAM)
```

> **Note :** L'image de la machine virtuelle Proxmox VE n'est pas incluse dans ce dépôt en raison de sa taille volumineuse (supérieure à 4 Go). Les sections suivantes détaillent la procédure pour reconstruire l'infrastructure.

---

## Installation et deploiement

### 1. Couche IaaS – Proxmox VE

1. **Création de la VM hôte dans VirtualBox** : Initialisez une machine virtuelle sous Debian 12 (64 bits) avec 4 Go de RAM, 2 vCPUs, un disque virtuel de 32 Go et une interface réseau configurée en mode ponté.

2. **Installation de l'hyperviseur** : Procédez à l'installation de Proxmox VE 9.1 en suivant la documentation officielle.

3. **Accès à la console d'administration** : Ouvrez un navigateur et connectez-vous sur `https://<IP_DE_LA_VM>:8006` (acceptez le certificat auto-signé).

4. **Acquisition des templates LXC** : Accédez à l'arborescence `local -> CT Templates -> Templates` et téléchargez les gabarits requis, par exemple `ubuntu-22.04-standard` ou `debian-12`.

5. **Déploiement d'un conteneur de test via CLI** :

```bash
pct create 101 local:vztmpl/ubuntu-22.04-standard_22.04-1_amd64.tar.zst \
  --hostname ct-tenant1 --memory 512 --cores 1 \
  --rootfs local-lvm:8 --net0 name=eth0,bridge=vmbr0,ip=192.168.1.101/24,gw=192.168.1.1 \
  --unprivileged 1 --pool POOL_TENANT1
pct start 101
```

6. **Configuration Multi-tenant** : Structurez l'isolation des clients en configurant les utilisateurs via `pveum user add`, en associant des rôles spécifiques (`TenantRole`) et en limitant la visibilité via les pools de ressources (`POOL_TENANT1`).

---

### 2. Couche PaaS – Coolify

1. **Création du conteneur support** : Déployez un conteneur LXC privilégié `CT 110` sous Ubuntu 22.04 équipé de 8 Go de RAM et de 30 Go d'espace disque.

2. **Configuration des fonctionnalités du noyau** : Dans l'onglet `Options -> Features` du conteneur, cochez les fonctionnalités `Nesting` (virtualisation imbriquée) et `keyctl`.

3. **Installation du moteur Docker** :

```bash
pct enter 110
curl -fsSL https://get.docker.com | sh
systemctl enable docker && systemctl start docker
```

4. **Installation de la solution Coolify** :

```bash
curl -fsSL https://cdn.coollabs.io/coolify/install.sh | bash
```

5. **Configuration initiale** : Accédez à l'interface d'administration via `http://<IP_PROXMOX_OU_CT>:8000` et procédez à l'initialisation du compte administrateur.

---

### 3. Couche SaaS – Applications deployees

La couche logicielle (SaaS) fournit aux utilisateurs finaux des applications applicatives autonomes hébergées centralement et prêtes à l'emploi.

#### Application A : Nextcloud (Gestion de Contenu et Collaboration)

Nextcloud est configuré et instancié directement depuis la bibliothèque de services de Coolify :

1. Depuis le tableau de bord Coolify, sélectionnez `New Resource` puis `Services` et choisissez `Nextcloud`.
2. Définissez les variables d'environnement requises (identifiants de l'administrateur, base de données MySQL).
3. Validez en cliquant sur `Deploy`. Coolify orchestre le déploiement des conteneurs applicatifs et de persistance associés.
4. L'accès s'effectue via l'adresse `http://<IP_PROXMOX_OU_CT>:8080`.

#### Application B : TaskManager Pro (Gestion Organisee et Multi-Tenant de Taches)

**TaskManager Pro** est une application web de gestion de projets développée sous le framework Python **Django**. Elle illustre l'implémentation d'une architecture logicielle multi-tenant au sein de notre cloud privé.

**Architecture Technique et Déploiement**

L'application est entièrement conteneurisée avec Docker et orchestrée via le PaaS Coolify. Le flux réseau d'entrée est traité par un serveur web **Nginx** agissant comme reverse proxy. Les requêtes sont ensuite transmises au serveur d'application WSGI **Gunicorn**, chargé d'exécuter l'application Django. Cette structure modulaire garantit de hautes performances, une maintenance facilitée et une excellente évolutivité.

**Fonctionnalités Clés**

- Isolation logique et étanche des données entre les différentes organisations (locataires/tenants).
- Gestion granulaire des utilisateurs, assignation des rôles et interface d'administration native Django.
- Outils de création, planification et suivi de projets et de tâches (incluant les sous-tâches).
- Attribution dynamique des tâches aux collaborateurs et suivi visuel de l'avancement via un tableau de bord de supervision dédié.

**Justification du Modèle SaaS**

TaskManager Pro répond rigoureusement aux critères du modèle SaaS : l'application est hébergée de manière centralisée, aucune installation n'est requise sur le poste client, l'administration ainsi que les mises à jour sont effectuées côté serveur, et l'infrastructure applicative est mutualisée tout en préservant le cloisonnement strict des données de chaque organisation.

---

## Fonctionnalites cles

| Fonctionnalité | Méthode d'implémentation dans l'architecture |
|---|---|
| **Isolation Multi-tenant** | Combinaison des Pools/ACL Proxmox au niveau IaaS et du cloisonnement applicatif Django au niveau SaaS. |
| **Mise à l'échelle horizontale** | Automatisation du clonage de conteneurs LXC (`pct clone`) déclenchée par des tâches planifiées Cron. |
| **Mise à l'échelle verticale** | Ajustement dynamique et à chaud des ressources de calcul (`pct set --memory/--cores`) s'appuyant sur cgroups v2. |
| **Déploiement Continu (CI/CD)** | Intégration de Webhooks Git configurés conjointement avec le moteur d'orchestration de Coolify. |
| **Sécurisation des Flux (SSL)** | Génération et renouvellement automatisés des certificats Let's Encrypt gérés par Traefik au sein du PaaS. |
| **Catalogue Applicatif SaaS** | Hébergement conjoint de solutions packagées comme Nextcloud, TaskManager Pro, Gitea ou WordPress. |

---

## Ameliorations possibles

- Implémentation d'une pile de supervision et de métrologie centralisée basée sur **Prometheus et Grafana**.
- Automatisation et externalisation des sauvegardes des conteneurs à l'aide de l'utilitaire `vzdump` avec une planification rigoureuse.
- Intégration d'un **Reverse Proxy global** (tel que HAProxy ou une instance Nginx dédiée) afin de centraliser et d'exposer l'ensemble des applicatifs via le port sécurisé standard 443.
- Évolution de la couche PaaS par l'intégration d'un orchestrateur de conteneurs léger **Kubernetes (k3s)** dans un environnement LXC dédié.
- Modernisation du mécanisme de scaling en remplaçant les scripts Bash séquentiels par un couplage entre Prometheus, Alertmanager et des récepteurs de Webhooks.

---

## Auteurs

- **EKOME Thalès**
- **WILSON-BAHUN Adjévi Mawougnon**
- **Brandon**

Étudiants en Ingénierie du Cloud Computing (INGC2) – Institut Africain d'Informatique (IAI) de Libreville.

Projet encadré et supervisé par **M. TAKOUMBO**.
