#!/bin/sh
# Script d'alerte Zabbix : ecrit chaque notification sur une ligne de /var/log/zabbix/alerts.log
# $1 = destinataire, $2 = sujet, $3 = message
printf '%s | %s | %s | %s\n' "$(date '+%F %T')" "$1" "$2" "$(printf '%s' "$3" | tr '\n' ' ')" >> /var/log/zabbix/alerts.log
