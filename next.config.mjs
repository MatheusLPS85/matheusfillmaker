/** @type {import('next').NextConfig} */
const nextConfig = {
  async redirects() {
    return [{ source: "/", destination: "/site.html", permanent: false }];
  },
};
export default nextConfig;
