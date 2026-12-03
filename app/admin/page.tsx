"use client";
import { useEffect, useState, useCallback } from "react";
import { supabase } from "@/lib/supabase";

type Project = { id: string; title: string; client: string | null; year: number | null; status: "draft" | "published" | "archived"; featured: boolean };
const box: React.CSSProperties = { background: "#111", border: "1px solid #262626", padding: 16, marginBottom: 16 };
const inp: React.CSSProperties = { background: "#080808", color: "#f5f5f5", border: "1px solid #262626", padding: 8, marginRight: 8 };
const btn: React.CSSProperties = { background: "#ff4d00", color: "#fff", border: 0, padding: "8px 14px", cursor: "pointer", marginRight: 6 };

export default function Admin() {
  const [uid, setUid] = useState<string | null>(null);
  const [pid, setPid] = useState<string | null>(null);
  const [ready, setReady] = useState(false);
  const [projects, setProjects] = useState<Project[]>([]);
  const [msg, setMsg] = useState("");

  const load = useCallback(async (user: string | null) => {
    if (!user) { setReady(true); return; }
    const m = await supabase.from("memberships").select("portfolio_id").eq("user_id", user).limit(1);
    const p = m.data?.[0]?.portfolio_id ?? null;
    setPid(p);
    if (p) {
      const r = await supabase.from("projects").select("id,title,client,year,status,featured").eq("portfolio_id", p).order("position");
      if (r.error) setMsg(r.error.message); else setProjects(r.data as Project[]);
    }
    setReady(true);
  }, []);

  useEffect(() => {
    supabase.auth.getSession().then(({ data }) => { const u = data.session?.user.id ?? null; setUid(u); load(u); });
    const { data: sub } = supabase.auth.onAuthStateChange((_e, s) => { const u = s?.user.id ?? null; setUid(u); load(u); });
    return () => sub.subscription.unsubscribe();
  }, [load]);

  async function auth(e: React.FormEvent<HTMLFormElement>, mode: "in" | "up") {
    e.preventDefault(); const f = new FormData(e.currentTarget);
    const cred = { email: String(f.get("email")), password: String(f.get("password")) };
    const r = mode === "in" ? await supabase.auth.signInWithPassword(cred) : await supabase.auth.signUp(cred);
    setMsg(r.error ? r.error.message : mode === "up" ? "Conta criada. Confirme o e-mail se a verificação estiver ativada, depois entre." : "");
  }
  async function createPortfolio(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault(); const f = new FormData(e.currentTarget);
    const r = await supabase.rpc("create_portfolio", { p_slug: String(f.get("slug")), p_name: String(f.get("name")) });
    if (r.error) setMsg(r.error.message); else load(uid);
  }
  async function addProject(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault(); const form = e.currentTarget; const f = new FormData(form);
    const title = String(f.get("title")).trim(); if (!title || !pid) return;
    const slug = title.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") + "-" + Date.now().toString(36).slice(-4);
    const r = await supabase.from("projects").insert({ portfolio_id: pid, title, slug, client: String(f.get("client")) || null, year: Number(f.get("year")) || null, position: projects.length });
    if (r.error) setMsg(r.error.message); else { setMsg(""); form.reset(); load(uid); }
  }
  async function patch(id: string, v: Partial<Project>) {
    const r = await supabase.from("projects").update({ ...v, updated_at: new Date().toISOString() }).eq("id", id);
    if (r.error) setMsg(r.error.message); else load(uid);
  }
  async function del(id: string) {
    if (!confirm("Excluir projeto?")) return;
    const r = await supabase.from("projects").delete().eq("id", id);
    if (r.error) setMsg(r.error.message); else load(uid);
  }

  if (!ready) return <p style={{ padding: 28 }}>Carregando…</p>;
  return (
    <main style={{ padding: 28, maxWidth: 900 }}>
      <h1>Cinefolio Admin</h1>
      {msg && <div style={{ ...box, borderColor: "#ff4d00" }}>{msg}</div>}
      {!uid && (<div style={box}>
        <form onSubmit={(e) => auth(e, "in")}>
          <input style={inp} name="email" type="email" placeholder="E-mail" required />
          <input style={inp} name="password" type="password" placeholder="Senha (mín. 6)" minLength={6} required />
          <button style={btn}>Entrar</button>
          <button style={{ ...btn, background: "#333" }} type="button" onClick={(e) => auth({ preventDefault() {}, currentTarget: (e.currentTarget as HTMLElement).closest("form")! } as unknown as React.FormEvent<HTMLFormElement>, "up")}>Criar conta</button>
        </form></div>)}
      {uid && !pid && (<form style={box} onSubmit={createPortfolio}>
        <p>Crie seu portfólio:</p>
        <input style={inp} name="name" placeholder="Nome" required />
        <input style={inp} name="slug" placeholder="endereço (ex: gleidson)" pattern="[a-z0-9-]{3,40}" required />
        <button style={btn}>Criar portfólio</button></form>)}
      {uid && pid && (<>
        <form style={box} onSubmit={addProject}>
          <input style={inp} name="title" placeholder="Título" required />
          <input style={inp} name="client" placeholder="Cliente" />
          <input style={{ ...inp, width: 80 }} name="year" type="number" placeholder="Ano" />
          <button style={btn}>Novo projeto</button></form>
        {projects.length === 0 ? <p>Nenhum projeto ainda.</p> : projects.map((p) => (
          <div key={p.id} style={{ ...box, display: "flex", justifyContent: "space-between", alignItems: "center" }}>
            <span>{p.featured ? "★ " : ""}{p.title} <small style={{ color: "#929292" }}>{p.client} {p.year} · {p.status}</small></span>
            <span>
              <button style={btn} onClick={() => patch(p.id, { status: p.status === "published" ? "draft" : "published" })}>{p.status === "published" ? "Despublicar" : "Publicar"}</button>
              <button style={{ ...btn, background: "#333" }} onClick={() => patch(p.id, { featured: !p.featured })}>Destaque</button>
              <button style={{ ...btn, background: "#600" }} onClick={() => del(p.id)}>Excluir</button>
            </span></div>))}
        <button style={{ ...btn, background: "#333" }} onClick={() => supabase.auth.signOut()}>Sair</button>
      </>)}
      {uid && <button style={{ ...btn, background: "#333", display: pid ? "none" : "inline" }} onClick={() => supabase.auth.signOut()}>Sair</button>}
    </main>
  );
}
