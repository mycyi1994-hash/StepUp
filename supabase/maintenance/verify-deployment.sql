-- Read-only post-deploy verification. Only boolean results are needed.
\set ON_ERROR_STOP on
begin read only;
do $$
begin
  if not exists (
    select from pg_db_role_setting d join pg_roles r on r.oid=d.setrole
      where r.rolname='authenticator' and d.setdatabase=0
        and 'pgrst.db_pre_request=public.access_gate'=any(d.setconfig)
  ) or exists (
    select from pg_db_role_setting d join pg_roles r on r.oid=d.setrole
      join pg_database b on b.oid=d.setdatabase cross join unnest(d.setconfig) c
      where r.rolname='authenticator' and b.datname=current_database()
        and c like 'pgrst.db_pre_request=%' and c <> 'pgrst.db_pre_request=public.access_gate'
  ) or not has_function_privilege('authenticated','public.access_gate()','EXECUTE')
    or not has_function_privilege('supabase_auth_admin','public.hook_before_user_created(jsonb)','EXECUTE')
    or has_function_privilege('anon','public.hook_before_user_created(jsonb)','EXECUTE')
    or not exists(select from economy.schema_migrations where name='0151_access_policy.sql')
    or not exists(select from economy.schema_migrations where name='0152_wallet_page.sql')
  then raise exception 'deployment validation failed'; end if;
end $$;
commit;
