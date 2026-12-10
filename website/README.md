# BOXING DEN website

A static site: `index.html`, `img/` and `fonts/`. No build step, nothing loaded from other hosts.

- **Steam link:** set `STEAM` at the top of the script in `index.html` to the store page URL; every
  "Wishlist on Steam" button uses it. Until then the buttons go to the Steam homepage.
- **Corner demo:** the numbers mirror `data/balance.json` (`corner.*`, `referee.*`, `motivation.calm`) and the
  formulas in `corner/corner_effects.gd`. If those change, update the constants in the script.
- **Tale of the tape:** values copied from `data/fighters/vale.json` and `brask.json`.
- **Art:** web images are made from the originals in `assets/art/`. The Tiny Mana Studios mark is cropped from the
  title-screen mockup; replace `img/tiny-mana.webp` with the official logo file when convenient.
- **Screenshots:** none yet. Add real in-game captures once the 3D fight exists; do not use mock-ups as gameplay.
- **Hosting:** any static host. On Netlify or Vercel, point at this repo with the base/root directory set to
  `website`, then add the custom domain and follow their DNS instructions.
