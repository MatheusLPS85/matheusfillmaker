-- Cria portfólio + vínculo de dono + aparência + categorias padrão, atomicamente e para o usuário logado.
create or replace function create_portfolio(p_slug text, p_name text) returns uuid
language plpgsql security definer set search_path=public as $$
declare pid uuid; c text; i int := 0;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  insert into profiles(id) values (auth.uid()) on conflict (id) do nothing;
  insert into portfolios(slug,name) values (lower(p_slug), p_name) returning id into pid;
  insert into memberships(portfolio_id,user_id,role) values (pid, auth.uid(), 'owner');
  insert into appearance(portfolio_id) values (pid);
  foreach c in array array['Filmes','Institucionais','Publicidade','Aftermovies','Fotografia','Drone','Edição de vídeo','Motion Design','VFX','Inteligência Artificial'] loop
    insert into categories(portfolio_id,label,slug,position) values (pid,c,lower(regexp_replace(c,'[^a-zA-Z]+','-','g')),i); i := i+1;
  end loop;
  return pid;
end $$;
revoke all on function create_portfolio(text,text) from public;
grant execute on function create_portfolio(text,text) to authenticated;

-- Corrige contas criadas antes da migração 0001 (sem perfil):
insert into profiles(id) select id from auth.users on conflict (id) do nothing;
