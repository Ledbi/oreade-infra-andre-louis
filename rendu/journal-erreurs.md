# Journal des erreurs — projet OréadeTrack (J4)

Je n'ai pas tout réussi du premier coup. Voici les erreurs que j'ai rencontrées, dans l'ordre, avec ce que j'en ai compris. Projet réalisé avec l'aide d'un assistant IA (Claude), qui m'a guidé pas à pas. J'ai tapé moi-même les commandes dans le lab.

| # | Heure | Symptôme | Cause | Correction |
|---|---|---|---|---|
| 1 | 10h58 | `ssh oreade@192.168.56.10` → *Connection refused* | openssh-server jamais installé sur adm (seulement sur n1/n2 au TP3) | `apt install openssh-server` depuis la console VirtualBox |
| 2 | 11h02 | *WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED!* | mon `known_hosts` Windows gardait la clé d'une ancienne VM qui avait la même IP (ligne 47) | empreinte vérifiée sur la console d'adm (`ssh-keygen -lf …ed25519_key.pub`), puis `ssh-keygen -R 192.168.56.10` |
| 3 | 11h09 | `sed: can't read /home/oreade/.bashrc` | compte `oreade` créé sans copie de `/etc/skel` | `cp -n /etc/skel/.bashrc /etc/skel/.profile ~/` |
| 4 | 11h14 | `oreade is not in the sudoers file` | `oreade` n'est pas dans le groupe `sudo` sur adm | `su -` puis `usermod -aG sudo oreade`, et reconnexion |
| 5 | 11h23 | `ERROR 1045 Access denied for user 'zabbix'@'localhost'` à l'import du schéma | mot de passe tapé différent de celui de l'utilisateur MariaDB | contrôle de `mysql.user`, puis `alter user` |
| 6 | 11h26 | même erreur 1045 | j'ai collé la commande avec le texte modèle `MOT_DE_PASSE` sans le remplacer | import avec ce mot de passe, puis changement et test `select 'connexion OK'` |
| 7 | 11h27 | `ERROR 1050 Table 'role' already exists` | un import précédent avait déjà commencé ; ensuite j'ai sauté l'étape `drop database` | `drop database` + `create database`, contrôle « 0 table avant import », puis réimport (203 tables) |
| 8 | 11h34 | langue française grisée dans l'assistant web | locale `fr_FR.UTF-8` non générée sur adm | `locale-gen` + redémarrage de php-fpm |
| 9 | 11h38 | « ne doit pas être un des mots de passe communs ou spécifiques au contexte » | Zabbix 7.0 refuse les mots de passe trop connus et ceux qui contiennent le nom du produit | nouveau mot de passe Admin original |
| 10 | 12h08 | panne détectée (2 problèmes) mais **rien dans alerts.log**, erreur `Media type disabled` | le type de média créé par l'API est **désactivé par défaut** | type de média activé, test refait : PROBLEM puis RESOLVED bien écrits |
| 11 | 14h15 | pendant une bascule normale, « Split-brain suspecte » (17 s) et « VIP indisponible » (30 s) | la VIP n'a **aucun** porteur le temps que n2 la reprenne : faux positif, et mesure réelle du RTO (~30 s) | analysé dans `projet-controle.md` §4, amélioration proposée avec `max(...,#2)` |
| 12 | 14h31 | `cd: /home/oreadeDownloadsrendu-J4: No such file or directory`, puis scp qui demande le mot de passe d'adm… vers adm | j'ai collé les commandes PowerShell dans la session SSH d'adm, au lieu d'un terminal Windows | Ctrl+C, nouvel onglet PowerShell (`PS C:\Users\…>`) |
| 13 | 15h00 | `zabbix_get : Le terme « zabbix_get » n'est pas reconnu` | commande Linux tapée dans PowerShell (l'inverse de l'erreur 12) | retour dans la session SSH d'adm ; onglets renommés ADM / WINDOWS |

**Ce que je retiens** :
- Lire le message d'erreur **en entier** avant de réessayer : les erreurs 5, 6 et 7 sont la même famille (« je relance sans comprendre »).
- Pour les secrets, toujours vérifier ce qui part réellement dans la commande.
- Un objet créé par l'API n'a pas forcément les mêmes valeurs par défaut que dans l'interface.
- Toujours regarder **l'invite** avant de coller : `PS C:\>` = Windows, `oreade@adm` = la VM.
- Un test de bout en bout trouve des choses qu'aucune relecture ne trouve (erreurs 10 et 11).
