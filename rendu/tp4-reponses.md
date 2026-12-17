# TP4 — Réponses aux questions (projet OréadeTrack, J4)

## 1. Les deux situations que détecte le déclencheur « split-brain »

Mon déclencheur est :

```
last(/n1/cluster.vip.local)+last(/n2/cluster.vip.local)<>1
```

La clé `cluster.vip.local` vaut 1 sur le nœud qui porte la VIP 192.168.56.100, et 0 sinon. Dans un cluster sain, il y a toujours **exactement un** porteur, donc la somme fait 1. Le déclencheur s'allume dans deux cas différents :

| Somme | Situation | Ce que ça veut dire | Impact client |
|---|---|---|---|
| **0** | **aucun porteur** | la VIP n'est plus nulle part : groupe `oreade_web` arrêté, ressource en échec, ou bascule en cours | service coupé |
| **2** | **deux porteurs** | n1 et n2 se croient chacun maîtres : c'est le vrai *split-brain* (perte du lien Corosync, sans fencing ni quorum dans notre lab) | réponses incohérentes, conflit ARP : deux machines annoncent la même IP |

Je l'ai vu en vrai :
- avec `pcs resource disable oreade_web`, la somme passe à **0** et l'alerte « Split-brain suspecte » arrive en même temps que « VIP indisponible » (voir `tp4-alerts.log`, 12:14) ;
- pendant une bascule normale (`pcs node standby n1`, 14:15), la somme est restée à **0 pendant 17 s**, le temps que n1 lâche la VIP et que n2 la reprenne. C'est un faux positif que j'analyse dans `projet-controle.md`.

Le cas **2** est le plus dangereux, et c'est celui que Pacemaker est censé empêcher avec le **fencing (STONITH)** et le **quorum**. Dans le lab, ils sont désactivés (`stonith-enabled=false`, `no-quorum-policy=ignore`), donc seul ce déclencheur nous prévient.

Limite que j'ai notée : si un agent ne répond plus du tout (nœud éteint), `last()` garde la dernière valeur connue. Le déclencheur ne voit donc pas tout seul la disparition d'un nœud. C'est le déclencheur « Cluster dégradé » (`cluster.nodes.online<2`, vu depuis l'autre nœud) qui couvre ce cas.

## 2. Différence entre `enabled` de l'agent et `enabled` de nginx

Les deux sont gérés par Ansible, mais avec des valeurs **opposées**, et c'est voulu :

| Service | Dans le rôle | Pourquoi |
|---|---|---|
| `zabbix-agent2` | `enabled: true` + `state: started` (rôle `monitoring`) | l'agent doit tourner **sur chaque nœud, tout le temps**, qu'il porte le service ou non. C'est justement quand un nœud est passif ou malade qu'on a besoin de ses mesures. systemd doit donc le relancer au démarrage. |
| `nginx` | `enabled: false` (rôle `web`, TP3) | nginx est une **ressource du cluster** (`oreade_nginx` dans le groupe `oreade_web`). C'est **Pacemaker** qui décide où et quand il tourne. Si systemd le démarrait au boot, nginx tournerait sur les deux nœuds en dehors du contrôle du cluster, et Pacemaker devrait corriger l'écart. |

En résumé : l'agent est un service **local** à chaque machine, géré par systemd. nginx est un service **réparti**, géré par Pacemaker. Ansible prépare les deux, mais il ne démarre que celui qui n'appartient pas au cluster.
