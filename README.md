# STRYCAP launch folder

index.html = the desk (deal database, evaluator, locked calls). scoreboard.html + scoreboard.json = public track record.

## Deploy free (pick one)
- Netlify: go to app.netlify.com/drop and drag this whole folder in. You get a live link in about a minute.
- GitHub Pages: new public repo, upload these files to the root, Settings > Pages > Deploy from branch > main > / (root).

## Custom domain
Buy a domain (Cloudflare, Namecheap, etc.), then add it in the Netlify or Pages settings and set the DNS records they show.

## Before you announce
1. Test on desktop and phone: add 3 deals, evaluate, lock a call, resolve it, back up, reload.
2. Have a lawyer review the disclaimer (footer on every page).
3. Clear the sample data warning is automatic once a visitor adds a real deal.

## Keeping the public record updated
Track record page > Make scoreboard.json > save it over scoreboard.json in this folder > redeploy. Post the head fingerprint in your newsletter.

## Limits
Each visitor's data stays in their own browser (private, but lost if they clear it). No accounts or shared database until the Supabase version.
