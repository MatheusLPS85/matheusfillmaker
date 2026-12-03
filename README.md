# Cinefolio — admin conectado ao Supabase

## Rodar
1. Crie um projeto em supabase.com. No SQL Editor, rode `supabase/migrations/0001_core.sql` e depois `0002_onboarding.sql`.
2. Copie `.env.example` para `.env.local` e preencha URL e chave **anon** (Project Settings > API).
3. Authentication > Providers > Email: para testar rápido, desative "Confirm email" (reative em produção).
4. `npm install && npm run dev` e abra http://localhost:3000/admin
5. Crie conta, entre, crie o portfólio e cadastre projetos. Tudo é salvo no Postgres sob RLS.

## Funciona
Cadastro/login reais, criação de portfólio (RPC), CRUD de projetos, publicar/despublicar, destaque, isolamento por RLS.

## Ainda NÃO existe
Upload de mídia, editor visual, mensagens/contato, site público lendo o banco, convites de equipe, domínios, SEO, analytics.
Limitação atual: sessão no navegador (supabase-js); falta migrar para @supabase/ssr + checagem server-side.
