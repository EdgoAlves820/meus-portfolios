# Central do Pc

**DevFeraBoy < / >**

[Português](README.md) • [English](README.en.md) • [Español](README.es.md) • [Français](README.fr.md)

**Version 1.1.1** — maintenance locale pour Windows 10 et Windows 11, en rouge, noir et blanc, avec le logo DevFeraBoy.

Central réunit maintenance guidée, diagnostic, nettoyage, réparation et outils supplémentaires dans un panneau local. Il ne promet pas de miracle et ne désactive pas les protections de Windows : il mesure et montre d’abord le problème, puis demande confirmation pour les actions qui modifient le système.

## Langues

Utilisez le sélecteur de langue en haut du panneau :

- **BR — Português**
- **US — English**
- **ES — Español**
- **FR — Français**

Le choix est enregistré dans le navigateur et suit le panneau, les outils lancés depuis Central, les questions, confirmations, rapports et en-têtes CSV générés. Si vous changez de langue pendant qu’un outil est en cours, la console déjà affichée est traduite et les prochaines étapes suivent aussi le nouveau choix. Les scripts téléchargés depuis le panneau utilisent déjà la langue choisie par défaut.

> Les messages générés par Windows lui-même — comme une partie de la sortie de DISM, SFC, chkdsk et les exceptions système — peuvent rester dans la langue installée dans Windows.

## Comment ouvrir

1. Extrayez le ZIP dans un dossier normal, comme Documents ou Bureau.
2. Ouvrez `Iniciar-Central.bat`.
3. Acceptez l’autorisation administrateur.
4. Le panneau s’ouvre dans le navigateur à `http://127.0.0.1:8787/`.
5. Gardez la fenêtre de Central ouverte pendant l’utilisation du panneau.

Si le port 8787 est occupé, Central essaie automatiquement les ports suivants et affiche l’adresse utilisée.

Pour créer un raccourci avec le logo sur le Bureau, ouvrez `Criar-Atalho.bat`.

## Outils

### Maintenance guidée

Guide la maintenance en séquence et demande confirmation avant chaque étape importante :

1. Point de restauration facultatif.
2. Vérification rapide du système, de la mémoire, du disque et du redémarrage en attente.
3. Diagnostic complet facultatif.
4. Nettoyage sûr facultatif.
5. Vérification du réseau et de la sécurité.
6. Réparation d’intégrité facultative avec DISM/SFC.
7. Résumé final HTML et journal dans le dossier `Documents\DevFeraBoy\Central-do-Pc`.

### Diagnostic complet

- Mesure le processeur, la mémoire, le disque et la fréquence en temps réel.
- Affiche les processus les plus lourds.
- Vérifie l’espace, SMART, la température si disponible, le démarrage, les événements et Defender.
- Génère une note de santé et un rapport HTML dans le dossier `Documents\DevFeraBoy\Central-do-Pc`.

### Nettoyage sûr

- Analyse temporaires, caches de navigateurs, cache GPU, miniatures, rapports d’erreur, dumps, Corbeille, dossiers vides et doublons.
- Affiche un rapport avant suppression.
- Demande catégorie par catégorie.
- Les doublons peuvent aller en quarantaine réversible dans `_Duplicados_Quarentena`, à la racine du disque.
- Génère un rapport HTML, un CSV des doublons et un journal des actions.

> Vérifiez le rapport des doublons avant de supprimer. Les dossiers de jeux, programmes et projets peuvent contenir volontairement des fichiers identiques.

### Réparateur Windows

- Crée un point de restauration si possible.
- Exécute DISM et SFC.
- Réinitialise le cache Windows Update en gardant des dossiers `.bak` pour vérification.
- Réenregistre l’application Sécurité Windows.
- Peut réparer avec un ISO de même version/édition/langue.
- Vérifie le lecteur système avec `chkdsk /scan`.
- Enregistre un journal complet dans le dossier `Documents\DevFeraBoy\Central-do-Pc`.

DISM et SFC peuvent prendre de nombreuses minutes. N’éteignez pas le PC pendant la réparation.

### Réseau et Internet

- Liste adaptateurs, IP, passerelle, DNS et informations Wi-Fi de base.
- Teste passerelle, Internet, DNS et HTTPS.
- Explique si le problème semble venir du PC, du routeur, du fournisseur, du DNS ou de HTTPS.
- Peut vider le DNS, renouveler l’IP et, seulement avec confirmation renforcée, réinitialiser Winsock/TCP-IP.

### Sécurité

- Affiche les antivirus enregistrés et l’état de Microsoft Defender.
- Vérifie pare-feu, UAC, Secure Boot, TPM et BitLocker si disponibles.
- Avertit en cas de redémarrage en attente et de trop nombreux administrateurs locaux.
- Met à jour les signatures et lance une analyse rapide ou complète de Defender.

Central ne désactive ni l’antivirus, ni le pare-feu, ni les autres protections.

### Anti-PUP avec quarantaine réversible

- Recherche des motifs connus d’adware, de programmes potentiellement indésirables (PUP) et de détournement de navigateur.
- Vérifie les programmes installés, le démarrage, les tâches planifiées, les services, les extensions et réglages de Chrome, Edge, Brave, Opera et Firefox, les raccourcis du navigateur, le fichier hosts, le proxy et le DNS.
- Classe les éléments trouvés en **Suppression recommandée** (motif connu), **À vérifier attentivement** (heuristique, peut être légitime) et **Information** (contexte).
- Génère un rapport HTML et un CSV dans le dossier `Documents\DevFeraBoy\Central-do-Pc`. Fonctionne sans réseau et sans droits d’administrateur obligatoires (sans administrateur, certaines zones peuvent être illisibles).

> La vérification elle-même lit et rapporte seulement. Ensuite, les éléments **Suppression recommandée** peuvent aller en **quarantaine réversible** : rien n'est supprimé définitivement — fichiers/raccourcis/extensions sont déplacés, tâches et services sont désactivés avec l'état d'origine enregistré, les valeurs Registre/hosts/proxy sortent avec sauvegarde, et un point de restauration est tenté avant. Pour annuler, ouvrez `anti-pup/Restaurar-Quarentena.bat`. La restauration élevée ne lit que la quarantaine système (dossier réservé aux administrateurs) et valide chaque élément du manifeste avant d'agir ; sans élévation, elle ne lit que votre quarantaine utilisateur. Les éléments **À vérifier attentivement** ne sont jamais supprimés automatiquement, et un programme installé connu se désinstalle manuellement dans Paramètres > Applications. Ce n'est pas un antivirus et il ne garantit pas que le PC est propre : la liste initiale de motifs est plus petite que celle d'un produit commercial. Pour un usage séparé, ouvrez `anti-pup/Iniciar-AntiPUP.bat`.

### Démarrage et performances

- Liste les programmes qui démarrent avec Windows.
- Affiche services automatiques tiers, tâches de démarrage/connexion, mode d’alimentation et processus utilisant le plus de mémoire.
- Exporte la liste de démarrage en CSV.
- Ouvre l’écran officiel des applications de démarrage pour ne désactiver que ce que vous reconnaissez.

### Sauvegarde et inventaire

- Affiche points de restauration et espace libre.
- Crée un point de restauration manuel.
- Exporte un inventaire HTML et des CSV des programmes, du démarrage, des pilotes et des périphériques en erreur.
- Exporte les pilotes installés dans le dossier `Documents\DevFeraBoy\Central-do-Pc`, avec avertissement de taille.
- Ouvre les paramètres de sauvegarde et la Restauration du système.

Utilisez l’inventaire avant de formater, changer de SSD, toucher aux pilotes ou faire une grosse réparation.

## Ordre recommandé

1. **Maintenance guidée** pour le parcours complet.
2. **Diagnostic** pour trouver le goulot d’étranglement.
3. **Nettoyage** si l’espace manque ou s’il y a beaucoup de temporaires/doublons.
4. **Sauvegarde et inventaire** avant les grosses réparations.
5. **Réparateur** si Windows Update ou les fichiers système échouent.
6. **Réseau, Sécurité, Anti-PUP et Démarrage** selon le symptôme.

Redémarrez le PC avant de commencer si une mise à jour ou une réparation est en attente.

## Confidentialité et sécurité

- Le panneau écoute uniquement sur `127.0.0.1`, c’est-à-dire cet ordinateur.
- Le panneau s'ouvre avec une clé à usage unique échangée contre un cookie de session `HttpOnly` ; les actions utilisent un jeton temporaire généré à chaque ouverture.
- Un seul outil fonctionne à la fois.
- Rapports et journaux sont enregistrés localement, dans le dossier `Documents\DevFeraBoy\Central-do-Pc` (créé automatiquement).
- Central n’envoie pas vos fichiers ni rapports sur Internet.
- Certains tests réseau accèdent à `1.1.1.1` et `www.microsoft.com` uniquement pour confirmer connectivité, DNS et HTTPS.

Les rapports peuvent contenir noms de programmes, chemins de fichiers, matériel et paramètres réseau. Vérifiez-les avant de les partager.

## Fichiers générés

Les noms commencent par `Central-do-Pc-`, par exemple :

- `Central-do-Pc-Manutencao-Guiada-AAAAMMJJ-HHMM.html`
- `Central-do-Pc-Diagnostico-AAAAMMJJ-HHMM.html`
- `Central-do-Pc-AntiPUP-YYYYMMDD-HHMM.html`
- `Central-do-Pc-AntiPUP-YYYYMMDD-HHMM.csv`
- `Central-do-Pc-Limpeza-AAAAMMJJ-HHMM.html`
- `Central-do-Pc-Reparo-AAAAMMJJ-HHMM.log`
- `Central-do-Pc-Rede-AAAAMMJJ-HHMM.log`
- `Central-do-Pc-Inventario-AAAAMMJJ-HHMM/inventario.html`

## Structure

```text
Central-do-Pc/
├── Iniciar-Central.bat
├── Central-PC.ps1
├── Central-PC.html
├── Criar-Atalho.bat
├── Criar-Atalho.ps1
├── README.md
├── README.en.md
├── README.es.md
├── README.fr.md
├── assets/
├── diagnostico/
├── limpeza/
├── reparo-do-pc/
├── anti-pup/
└── ferramentas/
    ├── Ferramentas-PC.ps1
    └── Manutencao-Guiada.ps1
```

Chaque dossier d’outil contient aussi un fichier `Iniciar-*.bat` pour un usage séparé.

## Problèmes fréquents

### Windows a demandé l’autorisation administrateur

C’est normal. Diagnostic complet, nettoyage des zones système, réparation, export des pilotes et certaines vérifications en ont besoin.

### Le panneau s’est ouvert, mais les boutons sont désactivés

Ouvrez-le avec `Iniciar-Central.bat`, pas directement via `Central-PC.html`. Gardez la fenêtre de Central ouverte.

### Le port était occupé

Central essaie automatiquement un autre port. Utilisez l’adresse affichée dans sa fenêtre.

### L’antivirus ou SmartScreen a averti au sujet du script

Les scripts PowerShell téléchargés depuis Internet peuvent déclencher un avertissement. Vérifiez que le ZIP vient de la source attendue, extrayez le dossier complet et n’exécutez pas de fichiers `.ps1` isolés d’origine inconnue.

### Un outil a pris longtemps

Le diagnostic mesure pendant 30 secondes ; la maintenance guidée utilise environ 15 secondes. Le nettoyage peut prendre du temps sur de gros disques. DISM, SFC et l’analyse complète de Defender peuvent durer longtemps. Utilisez **Arrêter** seulement si vous devez vraiment interrompre.

## Version 1.1.1

- Rapports, journaux, inventaire, pilotes, CSV et le résumé final sont maintenant enregistrés ensemble dans le dossier `Documents\DevFeraBoy\Central-do-Pc`, créé automatiquement — plus rien n'est éparpillé sur le Bureau. Le raccourci reste sur le Bureau.
- Guide pas à pas mis à jour en v1.1.1, avec le nouveau dossier de rapports.

## Version 1.1.0

- Nouveau module **Anti-PUP** dans la catégorie Sécurité : vérification d'adware, de programmes potentiellement indésirables (PUP) et de détournement de navigateur — programmes installés, démarrage, tâches, services, navigateurs/extensions, raccourcis, hosts, proxy et DNS — avec rapport HTML et CSV, en PT/EN/ES/FR, sans réseau.
- **Quarantaine réversible** pour les éléments de motif connu : rien n'est supprimé définitivement, tout a une sauvegarde et un manifeste, restaurable via `anti-pup/Restaurar-Quarentena.bat`. Les éléments heuristiques ne sont jamais supprimés automatiquement.
- Sécurité du panneau renforcée : clé d'ouverture à usage unique échangée contre un cookie de session `HttpOnly` + `SameSite=Strict`, CSP avec nonce et validation d'origine.
- Corrections : le Nettoyage ne rejette plus les dossiers de même longueur de chemin ; les lanceurs `.bat` fonctionnent depuis des dossiers avec apostrophe dans le nom ; la réinitialisation de Windows Update ne rallume que les services qui étaient allumés.
- Limite honnête : Anti-PUP n'est pas un antivirus et la liste initiale de motifs est plus petite que celle d'un produit commercial.

## Version 1.0.1

- Correction : changer de langue pendant qu’un outil est en cours traduit maintenant la console déjà affichée et applique le nouveau choix aux prochaines étapes et rapports.
- Correction : les messages Windows connus (point de restauration, DISM, SFC et chkdsk) suivent la langue choisie, sans traduire les chemins ni les clés du Registre.
- Correction : les boutons O/N/1/ENTER n’envoient que lorsqu’une question attend une réponse, affichent la réponse dans la console et avertissent lorsque l’outil travaille encore.

- Panneau local rouge, noir et blanc, avec **Central do Pc** et **DevFeraBoy < / >** sous le nom.
- Sélecteur de langue PT/EN/ES/FR en haut du panneau.
- Maintenance guidée avec confirmations et résumé final.
- Diagnostic, nettoyage, réparation, réseau, sécurité, démarrage et sauvegarde/inventaire.
- Menu fixe, mode clair/sombre, bouton retour en haut, animations douces et mise en page responsive.
- Statut vert quand connectée et rouge quand déconnectée.
- Rapports et journaux locaux avec l’identité DevFeraBoy.
