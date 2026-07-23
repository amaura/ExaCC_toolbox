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
order by m.used_percent desc,
         m.con_id,
         m.tablespace_name;

prompt
prompt === NOT EXECUTED: capacity-remediation templates (supply storage-specific values) ===
column exatb_tbs_template format a220 heading TEMPLATE

select '-- TEMPLATE: ALTER SESSION SET CONTAINER = ' ||
       case when c.name is not null then
         dbms_assert.enquote_name('"' || replace(c.name, '"', '""') || '"')
       else '<TARGET_CONTAINER>' end || '; ' ||
       case t.bigfile
         when 'YES' then
           'ALTER TABLESPACE ' ||
           dbms_assert.enquote_name('"' || replace(t.tablespace_name, '"', '""') || '"') ||
           ' RESIZE <new_size_gb>G;'
         else
           'ALTER TABLESPACE ' ||
           dbms_assert.enquote_name('"' || replace(t.tablespace_name, '"', '""') || '"') ||
           ' ADD DATAFILE ''<ASM_or_file_name>'' SIZE <size_gb>G AUTOEXTEND ON;'
       end exatb_tbs_template
from cdb_tablespaces t
left join v$containers c
  on c.con_id = t.con_id
where t.contents = 'PERMANENT'
  and t.status = 'ONLINE'
  and exists (
        select 1
        from cdb_tablespace_usage_metrics m
        where m.con_id = t.con_id
          and m.tablespace_name = t.tablespace_name
          and m.used_percent >= 80
      )
order by t.con_id, t.tablespace_name;

column con_name clear
column tablespace_name clear
column contents clear
column status clear
column bigfile clear
column used_gb clear
column max_gb clear
column used_pct clear
column exatb_tbs_template clear
