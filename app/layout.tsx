export const metadata = { title: "Cinefolio Admin", robots: "noindex" };
export default function Root({ children }: { children: React.ReactNode }) {
  return (<html lang="pt-BR"><body style={{ margin: 0, background: "#080808", color: "#f5f5f5", font: "14px system-ui" }}>{children}</body></html>);
}
