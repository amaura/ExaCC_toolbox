# Declarative shortcut registry. A user overlay at
# ~/.config/exatb/aliases.bash may call exatb_alias or exatb_unalias.

exatb_alias dbs          'exatb dbs'             'List database environment files on this VM'
exatb_alias nodes        'exatb nodes'           'List local and remote cluster nodes and status'
exatb_alias tal          'exatb alert tail'      'Follow the current database alert log'
exatb_alias cdal         'exatb alert cd'        'Change to the current alert-log directory'
exatb_alias talall       'exatb alert tail-all'  'Follow alert logs on all active cluster nodes'
exatb_alias dglag        'exatb dg lag'          'Show Data Guard configuration lag'
exatb_alias sqlp         'exatb sqlplus'          'Start SQL*Plus as SYSDBA'
exatb_alias sqlc         'exatb sqlcl'            'Start SQLcl as SYSDBA'
exatb_alias otop         'exatb oratop'           'Start Oracle oratop in real-time mode'
exatb_alias dbuse        'exatb use'              'Load and validate a CDB environment'
exatb_alias dbstat       'exatb db status'        'Show CRS database status'
exatb_alias dbstatall    'exatb db status --all'  'Show CRS status for all local database environments'
exatb_alias svcstatus    'exatb services'         'Show CRS database-service status'
exatb_alias adrproblems  'exatb adr problems'     'List ADR problems for the current instance'
exatb_alias adrincidents 'exatb adr incidents'    'List ADR incidents for the current instance'
exatb_alias patches      'exatb patches'          'List DB and Grid Oracle patches'

