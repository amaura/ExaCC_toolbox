-- exatb-name: topsql
-- exatb-description: Show top cached SQL by cumulative elapsed time across RAC instances.
-- exatb-license: Pack-free

column sql_id          format a13
column elapsed_s       format 999999990.0
column cpu_s           format 999999990.0
column avg_elapsed_ms  format 999999990.0
column executions      format 9999999990
column buffer_gets     format 9999999999990
column disk_reads      format 9999999999990
column sql_text        format a90

select *
from (
  select sql_id,
         plan_hash_value,
         sum(executions) executions,
         round(sum(elapsed_time) / 1e6, 1) elapsed_s,
         round(sum(cpu_time) / 1e6, 1) cpu_s,
         round(sum(elapsed_time) / nullif(sum(executions), 0) / 1e3, 1)
           avg_elapsed_ms,
         sum(buffer_gets) buffer_gets,
         sum(disk_reads) disk_reads,
         substr(max(sql_text) keep (dense_rank last order by last_active_time), 1, 90)
           sql_text
  from gv$sql
  where sql_id is not null
  group by sql_id, plan_hash_value
  order by sum(elapsed_time) desc
)
where rownum <= 30;

column sql_id clear
column elapsed_s clear
column cpu_s clear
column avg_elapsed_ms clear
column executions clear
column buffer_gets clear
column disk_reads clear
column sql_text clear
