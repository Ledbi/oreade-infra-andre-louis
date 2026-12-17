# Lot 4.1 — Mon contrôle : « Saurez-vous qu'une bascule a eu lieu cette nuit ? »

## 1. La question et pourquoi elle compte

Une bascule de la VIP ne coupe le site que **quelques secondes** : mes trois déclencheurs du lot 3 se rallument et s'éteignent presque aussitôt, et le matin il n'en reste rien dans le tableau de bord. Pourtant, une bascule veut toujours dire **qu'il s'est passé quelque chose** : un nœud planté, un redémarrage, un nginx en échec, ou une intervention que personne n'a annoncée. Dans un service réparti, la redondance **masque** les pannes : c'est exactement comme ça que le service a déjà tourné trois jours sur un seul nœud sans que personne ne le sache. Je veux donc que chaque changement de porteur laisse une **trace que quelqu'un doit lire**.

## 2. Item et déclencheur

**Items** : ceux du lot 2, dans mon modèle `Oreade cluster`.

| Hôte | Clé | Type | Intervalle |
|---|---|---|---|
| n1 / n2 | `cluster.vip.local` (UserParameter : `ip -4 -o addr show \| grep -c ' 192.168.56.100/'`) | Agent Zabbix, numérique non signé | 30 s |

**Déclencheur** : `Bascule OreadeTrack : la VIP a change de noeud (a verifier par l'astreinte)`

```
change(/n1/cluster.vip.local)<>0 or change(/n2/cluster.vip.local)<>0
```

`change()` compare la dernière valeur à la précédente. Dès qu'un nœud prend ou lâche la VIP, l'expression est vraie. Je regarde les deux nœuds pour le cas où l'un des deux ne répond plus du tout (son agent ne remonte plus de valeur, mais l'autre change).

- **Sévérité : Avertissement.** Le client n'est plus impacté (la VIP est revenue), mais il faut le savoir. Je ne voulais pas « Haut », pour ne pas réveiller quelqu'un la nuit pour une bascule qui a réussi. Le vrai réveil, c'est « VIP indisponible » (Désastre).
- **Pas de résolution automatique** (`OK event generation: None`, fermeture manuelle autorisée). Sinon, le problème se refermerait 30 s plus tard, à la mesure suivante, et la question du client resterait sans réponse. Ici, il reste ouvert jusqu'à ce que l'astreinte le ferme **en écrivant pourquoi**.
- Tag `service: oreadetrack`, et ajouté à l'action `Oreade - astreinte`, donc il est écrit dans `alerts.log`.

## 3. La preuve

Test le 17/12 vers 14h15 : la VIP était sur n1.

```
$ ssh ansible@192.168.56.11 sudo pcs node standby n1      # je provoque la bascule
$ zabbix_get -s 192.168.56.11 -k cluster.vip.local  ->  0
$ zabbix_get -s 192.168.56.12 -k cluster.vip.local  ->  1   # la VIP est sur n2
2026-12-17 14:15:12 | astreinte | PROBLEM: Bascule OreadeTrack : la VIP a change de noeud (a verifier par l'astreinte) | Hote: n1 | Severite: Warning | Debut: 2026.12.17 14:15:11 | Evenement: 134
$ ssh ansible@192.168.56.11 sudo pcs node unstandby n1    # je rétablis : la VIP RESTE sur n2 (stickiness)
```

Puis je ferme le problème à la main dans Zabbix, avec le message « Bascule comprise : test du contrôle 4.1… ». La ligne `RESOLVED` arrive dans `alerts.log`. Capture : `captures/05-controle-perso-bascule-detectee.jpg`.

## 4. Faux positifs et comment je les limite

1. **Les interventions prévues** (rolling update du TP3, `pcs node standby` pour maintenance) déclenchent l'alerte, alors que la bascule est voulue. Pour les limiter, je déclare une **période de maintenance** Zabbix sur n1/n2 avant l'intervention, ce qui supprime l'alerte. Et au pire, ce n'est qu'un Avertissement à fermer avec un commentaire.
2. **Ce que mon test m'a appris sur les autres déclencheurs** : pendant la bascule, la VIP n'était portée par **personne** pendant 17 s. Le déclencheur « Split-brain suspecte » (somme ≠ 1) s'est allumé 17 s, et « VIP indisponible » 30 s. C'est un faux positif de split-brain. Amélioration prévue : `max(/n1/cluster.vip.local,#2)+max(/n2/cluster.vip.local,#2)<>1`, qui ne crie que si la situation dure plus d'une mesure. Je ne l'ai pas encore appliquée, pour garder la détection de « VIP indisponible » rapide.
3. Un agent mort ne remonte plus de valeur : `change()` ne voit alors rien sur ce nœud. C'est pour ça que j'ai mis un `or` sur les deux nœuds, et que « Cluster dégradé » couvre la perte d'un nœud.
