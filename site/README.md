# gUn — site / landing page

Página estática publicada em **https://gun.vitoryeso.com** (domínio customizado) e **https://yesolabs-site.web.app** (projeto Firebase `yesolabs-site`, site `yesolabs-site`). DNS: `CNAME gun.vitoryeso.com -> yesolabs-site.web.app` na zona Cloud DNS `vitoryeso-com`; `_acme-challenge.gun.vitoryeso.com` TXT para validação do certificado. Não publique sem pedido explícito do autor.

## Estrutura

- `index.html`, `site.css` — landing page (PT-BR) com recursos, downloads, instruções e screenshots reais.
- `assets/` — logo atual (`brand-gun.png` + `brand-wm.png`), ícone e screenshots otimizadas.
- `firebase.json` — configuração de Hosting (`site: "yesolabs-site"`, `public: "."`).
- `.firebaserc` — projeto Firebase padrão (`yesolabs-site`).

## Atualizar assets a partir do repositório

Screenshots novas da UI atual:

```sh
python tools/capture_screenshots.py
```

O script usa o backend real com fixtures locais (sem rede), esconde o cursor customizado e espera os toasts antes de capturar.

Depois, gere os assets otimizados do site:

```sh
python - <<'PY'
from PIL import Image
for src, dst, size in [
    ("desktop/web/brand-gun.png", "site/assets/brand-gun.png", (298, 192)),
    ("desktop/web/brand-wm.png", "site/assets/brand-wm.png", (360, 194)),
    ("desktop/assets/icon.png", "site/assets/icon.png", (256, 256)),
    ("docs/screenshots/gun-controladora.png", "site/assets/screenshot-controladora.png", None),
    ("docs/screenshots/gun-explorar.png", "site/assets/screenshot-explorar.png", None),
    ("docs/screenshots/gun-saidas-eq.png", "site/assets/screenshot-saidas.png", None),
]:
    im = Image.open(src).convert("RGBA")
    if size:
        im.thumbnail(size, Image.LANCZOS)
    im.save(dst, "PNG", optimize=True)
PY
```

## Testar localmente

```sh
cd site
python -m http.server 8080
# abra http://127.0.0.1:8080/
```

## Deploy (Firebase Hosting) — somente com autorização

Pré-requisitos: `firebase-tools` (`npm i -g firebase-tools`) e login (`firebase login`).

```sh
cd site
firebase deploy --only hosting --project yesolabs-site
```

O projeto/site estão fixados em `.firebaserc` e `firebase.json`; o deploy publica em https://yesolabs-site.web.app e https://gun.vitoryeso.com. O domínio customizado está associado ao site no Firebase Hosting e resolvido via Cloud DNS (`gcloud dns record-sets ... --zone=vitoryeso-com`).

Links de download apontam para `https://github.com/vitoryeso/gUn/releases/latest` e para as tags `v1.x`; publique o site depois de anexar os instaladores na release correspondente.
