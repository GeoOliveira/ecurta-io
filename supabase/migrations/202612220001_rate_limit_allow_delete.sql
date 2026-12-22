-- DELETE /api/internal/v1/links/{id} foi publicado sem que as funções de
-- limite de requisições aceitassem o método: toda exclusão terminava em
-- "invalid rate limit configuration" e a API respondia 503.
-- Esta migration só acrescenta 'DELETE' à lista de métodos aceitos; o restante
-- de cada função é idêntico à versão anterior.

create or replace function public.check_and_record_geobot_rate_limit(
  p_source text,
  p_endpoint text,
  p_method text,
  p_request_id text,
  p_minute_limit int,
  p_hour_limit int,
  p_day_limit int
)
returns table(allowed boolean,limit_value int,remaining int,reset_at bigint)
language plpgsql
security definer
set search_path=public
as $$
declare
  v_minute int;
  v_hour int;
  v_day int;
begin
  if p_source<>'geobot'
    or p_method not in ('GET','POST','PATCH','DELETE')
    or p_minute_limit<1
    or p_hour_limit<1
    or p_day_limit<1 then
    raise exception 'invalid rate limit configuration';
  end if;
  perform pg_advisory_xact_lock(hashtext(p_source||':'||p_endpoint));
  select count(*) into v_minute from public.integration_api_events where integration_source=p_source and endpoint=p_endpoint and action='request_received' and created_at>=now()-interval '1 minute';
  select count(*) into v_hour from public.integration_api_events where integration_source=p_source and endpoint=p_endpoint and action='request_received' and created_at>=now()-interval '1 hour';
  select count(*) into v_day from public.integration_api_events where integration_source=p_source and endpoint=p_endpoint and action='request_received' and created_at>=now()-interval '1 day';
  if v_minute>=p_minute_limit then
    return query select false,p_minute_limit,0,extract(epoch from now()+interval '1 minute')::bigint;
    return;
  end if;
  if v_hour>=p_hour_limit then
    return query select false,p_hour_limit,0,extract(epoch from now()+interval '1 hour')::bigint;
    return;
  end if;
  if v_day>=p_day_limit then
    return query select false,p_day_limit,0,extract(epoch from now()+interval '1 day')::bigint;
    return;
  end if;
  insert into public.integration_api_events(integration_source,request_id,endpoint,method,status_code,action)
  values(p_source,p_request_id,p_endpoint,p_method,0,'request_received');
  return query select true,p_minute_limit,greatest(0,p_minute_limit-v_minute-1),extract(epoch from now()+interval '1 minute')::bigint;
end;
$$;

revoke all on function public.check_and_record_geobot_rate_limit(text,text,text,text,int,int,int) from public,anon,authenticated;
grant execute on function public.check_and_record_geobot_rate_limit(text,text,text,text,int,int,int) to service_role;

create or replace function public.check_and_record_integration_rate_limit_v2(
  p_source text,
  p_endpoint text,
  p_method text,
  p_request_id text,
  p_minute_limit int,
  p_hour_limit int,
  p_day_limit int
)
returns table(allowed boolean,limit_value int,remaining int,reset_at bigint)
language plpgsql
security definer
set search_path=public
as $$
declare
  v_minute int;
  v_hour int;
  v_day int;
begin
  if p_source<>'alcance_ia'
    or p_method not in ('GET','POST','PATCH','DELETE')
    or p_minute_limit<1
    or p_hour_limit<1
    or p_day_limit<1 then
    raise exception 'invalid rate limit configuration';
  end if;
  perform pg_advisory_xact_lock(hashtext(p_source||':'||p_endpoint));
  select count(*) into v_minute from public.integration_api_events where integration_source=p_source and endpoint=p_endpoint and action='request_received' and created_at>=now()-interval '1 minute';
  select count(*) into v_hour from public.integration_api_events where integration_source=p_source and endpoint=p_endpoint and action='request_received' and created_at>=now()-interval '1 hour';
  select count(*) into v_day from public.integration_api_events where integration_source=p_source and endpoint=p_endpoint and action='request_received' and created_at>=now()-interval '1 day';
  if v_minute>=p_minute_limit then
    return query select false,p_minute_limit,0,extract(epoch from now()+interval '1 minute')::bigint;
    return;
  end if;
  if v_hour>=p_hour_limit then
    return query select false,p_hour_limit,0,extract(epoch from now()+interval '1 hour')::bigint;
    return;
  end if;
  if v_day>=p_day_limit then
    return query select false,p_day_limit,0,extract(epoch from now()+interval '1 day')::bigint;
    return;
  end if;
  insert into public.integration_api_events(integration_source,request_id,endpoint,method,status_code,action)
  values(p_source,p_request_id,p_endpoint,p_method,0,'request_received');
  return query select true,p_minute_limit,greatest(0,p_minute_limit-v_minute-1),extract(epoch from now()+interval '1 minute')::bigint;
end;
$$;

revoke all on function public.check_and_record_integration_rate_limit_v2(text,text,text,text,int,int,int) from public,anon,authenticated;
grant execute on function public.check_and_record_integration_rate_limit_v2(text,text,text,text,int,int,int) to service_role;
