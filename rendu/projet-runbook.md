# Runbook d'astreinte — OréadeTrack

> **À lire d'abord (2 minutes).** Le site OréadeTrack est servi par **deux serveurs**, `n1` (192.168.56.11) et `n2` (192.168.56.12), en actif/passif. Un seul sert à la fois : celui qui porte l'**adresse du service (VIP) 192.168.56.100**. Le cluster (Pacemaker/Corosync) déplace tout seul la VIP et nginx d'un serveur à l'autre. La supervision Zabbix tourne sur `adm` (192.168.56.10), interface http://192.168.56.10:8080, tableau de bord **Oreade - Exploitation**.
>
> **Où taper les commandes :** connecte-toi sur adm (`ssh oreade@192.168.56.10`). Depuis adm, on pilote les nœuds avec `ssh ansible@192.168.56.11 sudo <commande>` (pas de mot de passe à taper).
>
> **Règle d'or :** on **regarde avant de toucher**, et on note l'heure de chaque action dans le ticket.

---

## Alerte : VIP OreadeTrack indisponible (service coupe pour les clients) — sévérité Désastre

**Ce que ça veut dire** : depuis adm, l'adresse du site (192.168.56.100, port 80) ne répond plus.
**Impact client probable** : **service coupé.**

**Premières vérifications** (dans l'ordre) :
1. *Client* : `curl -s --max-time 3 http://192.168.56.100/health` → attendu `ok`. Si c'est `ok`, c'était une coupure brève (bascule) : passe à la fiche « Bascule ».
2. *Ressource cluster* : `ssh ansible@192.168.56.11 sudo pcs status` → attendu `oreade_vip` et `oreade_nginx` **Started** sur le même nœud. Cherche `Stopped`, `FAILED`, `disabled` ou des *Failed Resource Actions*.
3. *Appartenance* : dans la même sortie, `Online: [ n1 n2 ]`. Si un nœud est `OFFLINE`, ouvre aussi la fiche « Cluster dégradé ».
4. *Réseau* : `ping -c2 192.168.56.11 ; ping -c2 192.168.56.12` → les deux répondent.
5. *Service local* (sur le nœud qui devrait porter le service) : `ssh ansible@<ip> sudo nginx -t` → `syntax is ok`, puis `ssh ansible@<ip> sudo journalctl -u pacemaker -n 30`.

**Actions autorisées** sans escalade :
- ressource désactivée par erreur : `sudo pcs resource enable oreade_web` ;
- ressource en échec après correction de la cause : `sudo pcs resource cleanup oreade_web` ;
- revérifier le point 1 dans les 60 s.

**À ne surtout pas faire** :
- démarrer nginx à la main (`systemctl start nginx`) ou ajouter la VIP avec `ip addr add` : on court-circuite le cluster et on risque un **split-brain** ;
- redémarrer les deux nœuds en même temps ;
- `pcs cluster destroy`.

**Escalade** : si le service n'est pas revenu en **15 minutes**, appeler le responsable d'exploitation (N2). Tout de suite si les deux nœuds sont `OFFLINE`.

---

## Alerte : Split-brain suspecte : la VIP n'a pas exactement un porteur — sévérité Haut

**Ce que ça veut dire** : soit **aucun** serveur ne porte l'adresse du site, soit **les deux** la portent en même temps.
**Impact client probable** : **service coupé** (0 porteur) ou **données incohérentes** (2 porteurs).

**Premières vérifications** :
1. *Combien de porteurs ?* `zabbix_get -s 192.168.56.11 -k cluster.vip.local ; zabbix_get -s 192.168.56.12 -k cluster.vip.local` → attendu un `1` et un `0`.
   - `0` et `0` : même diagnostic que « VIP indisponible ». Si l'alerte dure moins de 30 s, c'est une **bascule normale** (faux positif connu).
   - `1` et `1` : **vrai split-brain**, continue.
2. *Appartenance* : `ssh ansible@192.168.56.11 sudo corosync-quorumtool -s` **et** la même chose sur .12 → attendu `Nodes: 2` des deux côtés. Si chacun ne voit que lui-même, le lien entre les deux est coupé.
3. *Réseau* : depuis n1, `ping -c2 192.168.56.12` (et l'inverse). Vérifier aussi le pare-feu : `sudo nft list ruleset` (UDP 5405 pour Corosync).

**Actions autorisées** sans escalade : en cas de split-brain confirmé, **arrêter le cluster sur UN seul nœud**, celui qui ne devrait pas servir : `ssh ansible@192.168.56.12 sudo pcs cluster stop`. Le service continue sur l'autre. Noter l'heure.

**À ne surtout pas faire** : laisser tourner les deux porteurs « en attendant », ou arrêter le cluster sur les **deux** nœuds.

**Escalade** : un vrai split-brain (1 + 1) se signale **immédiatement** au N2, même s'il a été contenu. C'est le symptôme d'un problème réseau ou de configuration, et dans ce lab il n'y a pas de fencing pour nous protéger.

---

## Alerte : Cluster OreadeTrack degrade : moins de 2 noeuds en ligne — sévérité Moyen

**Ce que ça veut dire** : le site marche, mais sur **un seul** serveur. Il n'y a plus de secours.
**Impact client probable** : **aucun** pour l'instant. La prochaine panne coupera le service.

**Premières vérifications** :
1. *Client* : `curl -s http://192.168.56.100/health` → `ok`.
2. *Appartenance* : `ssh ansible@192.168.56.11 sudo pcs status` → quel nœud est `OFFLINE` ou `standby` ?
3. *Réseau* : `ping -c2 <ip du nœud absent>`. S'il ne répond pas, la machine est éteinte ou isolée (regarder la console VirtualBox).
4. *Service local* (si la machine répond) : `ssh ansible@<ip> sudo systemctl status corosync pacemaker` → les deux `active (running)`.
5. *Système* : `ssh ansible@<ip> df -h / ; free -m`. Un disque plein ou la mémoire saturée peuvent faire tomber le cluster.

**Actions autorisées** sans escalade :
- nœud en standby oublié : `sudo pcs node unstandby <n1|n2>` ;
- services du cluster arrêtés : `sudo pcs cluster start` sur ce nœud ;
- puis, depuis adm : `cd ~/oreade-infra && ansible-playbook site.yml --check --diff`, pour vérifier que le nœud est conforme.

**À ne surtout pas faire** : toucher au nœud qui **sert** actuellement le site, ou redémarrer le survivant pour « voir si ça repart ».

**Escalade** : si le nœud n'est pas revenu en **1 heure**, ou s'il est matériellement mort.

---

## Alerte : Bascule OreadeTrack : la VIP a change de noeud (a verifier par l'astreinte) — sévérité Avertissement

**Ce que ça veut dire** : l'adresse du site est passée d'un serveur à l'autre. Le service a été coupé quelques secondes (environ 30 s mesurées).
**Impact client probable** : **aucun** maintenant, une coupure brève au moment de la bascule.

**Premières vérifications** :
1. *Client* : `curl -s http://192.168.56.100/health` → `ok`.
2. *Pourquoi ?* `ssh ansible@192.168.56.11 sudo pcs status --full` → voir les *Failed Resource Actions* et l'historique des nœuds.
3. *Quand et quoi ?* Dans Zabbix, **Surveillance → Problèmes → Historique**, filtrer sur le tag `service: oreadetrack` : y a-t-il eu « VIP indisponible » ou « Cluster dégradé » juste avant ?
4. *Intervention prévue ?* `cd ~/oreade-infra && git log --oneline -5` pour voir s'il y a eu une mise à jour ou un rolling update.

**Actions autorisées** sans escalade : si la cause est comprise (intervention prévue, échec ponctuel réparé), `sudo pcs resource cleanup oreade_web`, puis **fermer le problème dans Zabbix** avec un commentaire qui explique la cause.

**À ne surtout pas faire** : remettre la VIP sur l'autre nœud « par habitude » (`pcs resource move`). Ça provoque une 2ᵉ coupure, et ça laisse une contrainte de localisation qu'il faudra retirer (`pcs resource clear`).

**Escalade** : si la cause est inconnue, ou si c'est la **2ᵉ bascule en 24 h**, envoyer un ticket au N2 le matin (pas de réveil).
