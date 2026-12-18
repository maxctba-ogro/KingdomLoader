# Kingdom Loader

**Kingdom Loader** é um *modloader* para **Kingdom Rush 6: Genesis (PC)** — versão do jogo 3.00.018.

Ele é um único arquivo que você instala uma vez na pasta do jogo e que passa a carregar os mods automaticamente quando o jogo abre. Sem ele, cada mod precisaria ser instalado e gerenciado separadamente.

O Kingdom Loader já vem **embutido com 2 mods**:

| Mod | O que faz |
|---|---|
| **EHcamp** | Aumenta o limite de heróis: 2 → 3 na campanha e 4 → 6 no Hero Party. Veja o guia completo em [`mods/EHcamp_README.md`](mods/EHcamp_README.md). |
| **Hero Damage Overlay** | Mostra um painel com o dano causado por cada herói e habilidade, em tempo real, durante as batalhas. Veja [`mods/hero_damage_overlay_README.md`](mods/hero_damage_overlay_README.md). |

---

## 📥 Instalação

1. Feche o jogo.
2. Pressione `Win+R`, digite `%APPDATA%\kingdom_rush_genesis` e pressione Enter.
3. **Faça uma cópia do arquivo `settings.lua`** (é por ele que a remoção é feita depois).
4. Extraia o conteúdo do pacote do Kingdom Loader nessa pasta. Ao final, `KingdomLoader.lua`, `KingdomLoaderConfig.lua` e a pasta `mods` devem estar ao lado de `settings.lua`:

```
%APPDATA%\kingdom_rush_genesis\
|   KingdomLoader.lua
|   KingdomLoaderConfig.lua
|   mods\
|   settings.lua
```

5. Abra `settings.lua` num editor de texto e localize a linha `custom_script`:
   - Se ela já existe, troque o valor dela para `"KingdomLoader"`.
   - Se não existe, adicione `["custom_script"] = "KingdomLoader";` dentro da tabela `obj1`.
   - Deve existir **apenas uma** linha `custom_script`.
6. Abra o jogo. Pronto — os dois mods já estão ativos.

Para conferir: na campanha deve haver 3 espaços de herói (EHcamp), e durante uma batalha aparece o painel de dano (Hero Damage Overlay). No painel, **H** oculta/mostra e **R** zera a contagem.

## ⚙️ Ligando e desligando mods individualmente

Abra `KingdomLoaderConfig.lua` e altere `enabled = true` para `false` no mod que quiser desligar. Salve e reinicie o jogo.

## 🗑️ Desinstalação

1. Feche o jogo.
2. Em `settings.lua`, devolva a linha `custom_script` ao valor anterior (ou remova a linha, se o jogo não tinha nenhuma).
3. Apague da pasta `%APPDATA%\kingdom_rush_genesis\`:
   - `KingdomLoader.lua`
   - `KingdomLoaderConfig.lua`
   - a pasta `mods\`

> **Atenção:** se você usou o EHcamp, os salvamentos feitos com ele podem manter o 3º herói da campanha e os heróis 05/06 do Hero Party, que o jogo original não consegue remover. O passo a passo para limpar os salvamentos está no tópico de desinstalação do [`mods/EHcamp_README.md`](mods/EHcamp_README.md).

## 🐛 Problemas?

Verifique se os arquivos estão diretamente em `%APPDATA%\kingdom_rush_genesis\` e se existe apenas uma linha `custom_script` em `settings.lua`. Se o problema persistir, abra uma Issue descrevendo o que aconteceu e a versão do jogo.
