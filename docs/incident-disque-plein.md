# Incident : disque plein au lancement de Docker Compose

**Date :** 02/12/2026
**Machine :** EC2 `devops-demo` (Ubuntu 24.04, t2.large, us-east-1)

## Symptôme attendu

`docker compose up` échoue pendant le téléchargement des images avec l'erreur :

```
no space left on device
```

## Diagnostic

Avant de lancer le projet, j'ai vérifié l'espace disque :

```
$ df -h
Filesystem      Size  Used Avail Use% Mounted on
/dev/root       6.8G  3.0G  3.8G  45% /
```

Le disque de l'EC2 était resté à la taille par défaut (8 Go). Avec 3,8 Go libres,
les images des 26 conteneurs ne pouvaient pas tenir : Docker les range dans `/var/lib/docker`, sur la partition `/`.

## Cause

Volume EBS trop petit pour une application de cette taille.

## Correction (sans arrêter l'instance)

1. **Agrandir le volume** dans la console AWS : EC2 → Volumes → *Modify volume* → 8 Go → 30 Go.
2. **Agrandir la partition** :
   ```
   lsblk                        # xvda = 30G, mais xvda1 (/) = 7G
   sudo growpart /dev/xvda 1    # xvda1 passe à 29G
   ```
3. **Agrandir le système de fichiers** :
   ```
   sudo resize2fs /dev/xvda1
   df -h                        # / affiche maintenant ~29G
   ```

## Résultat

`docker compose up -d` a téléchargé toutes les images, et les 26 conteneurs sont en `running`.

## Ce que j'en retiens

- Vérifier l'espace disque (`df -h`) **avant** de lancer un gros projet, plutôt qu'après la panne.
- Agrandir un disque EC2 se fait en 3 temps : volume (console), partition (`growpart`), système de fichiers (`resize2fs`).
- Prévention : prévoir un disque d'au moins 30 Go dès la création de l'instance pour ce projet.
