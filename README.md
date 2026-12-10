# aivim.vim

Plugin **Vim 9 natif** (pas Neovim) pour dialoguer avec des agents de code via le protocole **ACP** (Agent Client Protocol) — pensé pour poser des questions rapides sur du code ou déclencher des refactos sans quitter Vim.

- **100 % Vim9script natif** : aucune dépendance Node/Python (`job_start()`, `popup_create()`, `matchfuzzy()`).
- **Providers ACP intégrés** (identiques à Golemik) :
  - `claude` (`claude-agent-acp`)
  - `opencode` (`opencode acp`)
  - `codex` (`codex-acp`)
  - `antigravity` (`agy acp --process-per-session`)
  - `vibe` (`vibe-acp`)
  - `custom` (configurable dans `~/.vimrc`)
- **Contexte & mentions `@`** :
  - Sélection visuelle attachée automatiquement (`fichier:L10-L42`).
  - `@current` (buffer actif) et `@{fichier}` avec **autocomplete fuzzy natif** dès qu'on tape `@`.
- **Double UI** : panneau latéral `vsplit` et fenêtre flottante `popup` Vim 9, basculables à la volée (`<leader>am`).
- **Permissions automatiques** (configurable `auto` / `ask`) + `:checktime` automatique après chaque outil/tour.

## Prérequis

- **Vim 9.1+** avec support `+job`, `+channel`, `+popupwin`.
- Au moins un CLI ACP installé (`opencode`, `vibe-acp`, `claude-agent-acp`, `codex-acp` ou `agy`).

## Installation (vim-plug)

```vim
Plug 'fmflurry/aivim.vim'
```

## Configuration (optionnelle)

```vim
" Provider par défaut (vide = premier provider installé détecté)
let g:aivim_provider = 'opencode'   " claude | opencode | codex | antigravity | vibe | custom

" Interface par défaut : 'vsplit' ou 'popup'
let g:aivim_ui = 'vsplit'

" Permissions ACP : 'auto' (tout accepter dans la session) ou 'ask' (popup par outil)
let g:aivim_permissions = 'auto'

" Afficher les appels d'outils et réflexions par défaut (0 = masqué, 1 = affiché)
let g:aivim_show_activity = 0

" Provider ACP personnalisé (optionnel)
" let g:aivim_custom_provider = {
"   \ 'label': 'Mon Agent',
"   \ 'command': 'my-acp-agent',
"   \ 'args': ['--acp'],
"   \ }
```

## Commandes & raccourcis

| Raccourci | Commande | Action |
|---|---|---|
| `<leader>aa` (Normal / Visuel) | `:AiToggle` | Ouvrir/fermer l'UI (en mode visuel, attache la sélection) |
| — | `:[range]AiAsk [prompt]` | Ouvrir l'UI et envoyer directement un prompt |
| `<leader>am` | `:AiMode` | Basculer entre `vsplit` et `popup` |
| `<leader>ap` | `:AiProvider [id]` | Choisir ou changer de provider ACP |
| `<leader>an` | `:AiNew` | Démarrer une nouvelle session ACP |
| `<leader>at` / `t` / `<C-t>` | `:AiToggleActivity` | Afficher ou masquer les appels d'outils et la réflexion (masqués par défaut) |
| `<C-c>` (dans l'UI) | `:AiCancel` | Annuler le tour en cours |
| `<C-x>` (dans l'UI) | `:AiClearContext` | Retirer la sélection attachée |

### Dans la zone de saisie
- **Mode `vsplit`** : `<C-s>` (Insert/Normal) ou `<CR>` (Normal) pour envoyer, `@` pour l'autocomplete fuzzy (`@current`, `@{fichier}`), `<C-p>` changer de provider, `q` (Normal) fermer.
- **Mode `popup`** : `<CR>` envoyer, `<C-j>` retour à la ligne, `@` + `<Tab>`/`<CR>` pour l'autocomplete fuzzy, `<PageUp>`/`<PageDown>` scroller le chat, `<C-o>` basculer en `vsplit`, `<Esc>` fermer.

## Tests

```bash
vim -Nu NONE -Es -S test/run_tests.vim
```
