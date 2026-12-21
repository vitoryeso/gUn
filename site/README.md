# gUn — site / landing page

Página estática publicada em **https://yesolabs-site.web.app** (projeto Firebase `yesolabs-site`, site `yesolabs-site`). Não publique sem pedido explícito do autor.

## Estrutura

- `index.html`, `site.css` — landing page (PT-BR) com recursos, downloads, instruções e screenshots reais.
- `assets/` — ícone, wordmark e screenshots copiados de `desktop/assets/` e `docs/screenshots/`.
- `firebase.json` — configuração de Hosting (`site: "yesolabs-site"`, `public: "."`).
- `.firebaserc` — projeto Firebase padrão (`yesolabs-site`).

## Atualizar assets a partir do repositório

```sh
cp desktop/assets/icon.png site/assets/icon.png
cp desktop/web/brand-wm.png site/assets/brand-wm.png
cp docs/screenshots/gun-controladora.png site/assets/screenshot-controladora.png
cp docs/screenshots/gun-explorar.png site/assets/screenshot-explorar.png
cp docs/screenshots/gun-saidas-eq.png site/assets/screenshot-saidas.png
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

O projeto/site estão fixados em `.firebaserc` e `firebase.json`; o deploy publica em https://yesolabs-site.web.app. Se um domínio customizado for usado, configure em Hosting → Custom domains no console do Firebase.

Links de download apontam para `https://github.com/vitoryeso/gUn/releases/latest` e para as tags `v1.x`; publique o site depois de anexar os instaladores na release correspondente.
