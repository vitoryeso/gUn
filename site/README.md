# gUn — site / landing page

Página estática pronta para Firebase Hosting. Não publique sem pedido explícito do autor.

## Estrutura

- `index.html`, `site.css` — landing page (PT-BR) com recursos, downloads, instruções e screenshots reais.
- `assets/` — ícone, wordmark e screenshots copiados de `desktop/assets/` e `docs/screenshots/`.
- `firebase.json` — configuração de Hosting (`public: "."`).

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
firebase init hosting      # apenas na primeira vez; escolha o projeto e public "."
# ou use o firebase.json já pronto:
firebase deploy --only hosting --project SEU_FIREBASE_PROJECT_ID
```

O projeto Firebase não está fixado no repositório (`.firebaserc` fica a critério do deploy). Se um domínio customizado for usado, configure em Hosting → Custom domains no console do Firebase.

Links de download apontam para `https://github.com/vitoryeso/gUn/releases/latest` e para as tags `v1.x`; publique o site depois de anexar os instaladores na release correspondente.
