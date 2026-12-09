-- exatb-name: tbs
-- exatb-description: Show permanent and temporary tablespace capacity visible in the current container.
-- exatb-license: Pack-free

column con_name        format a24
column tablespace_name format a30
column contents        format a10
column status          format a9
column bigfile         format a7
column used_gb         format 9999990.00
column max_gb          format 9999990.00
column used_pct        format 990.00

select m.con_id,
       c.name con_name,
       m.tablespace_name,
       t.contents,
       t.status,
       t.bigfile,
       round(m.used_space * t.block_size / power(1024, 3), 2) used_gb,
       round(m.tablespace_size * t.block_size / power(1024, 3), 2) max_gb,
       round(m.used_percent, 2) used_pct
from cdb_tablespace_usage_metrics m
join cdb_tablespaces t
  on t.con_id = m.con_id
 and t.tablespace_name = m.tablespace_name
left join v$containers c
  on c.con_id = m.con_id
order by m.con_id,
         m.tablespace_size * t.block_size desc,
         m.tablespace_name;

column con_name clear
column tablespace_name clear
column contents clear
column status clear
column bigfile clear
column used_gb clear
column max_gb clear
column used_pct clear
