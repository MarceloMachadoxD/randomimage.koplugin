# Guia de arquitetura (para quem vem de Java/Kotlin)

Este guia explica como o RandomImage funciona e como ler o código sem
experiência prévia em Lua. Os comentários no código ficam em inglês, como
manda o projeto. Este documento é a versão em português.

## O que o plugin faz

Com o Kindle dormindo, o plugin agenda um alarme RTC (relógio de hardware).
Quando o alarme dispara, o plugin acorda o aparelho, troca a imagem da tela de
descanso por uma imagem aleatória de uma pasta e volta a dormir. O plugin roda
dentro do KOReader, um leitor de e-books escrito em Lua.

## Duas camadas: módulos puros e módulos de shell

A regra central do projeto é manter as decisões em módulos que não conhecem o
KOReader e manter o código que fala com o KOReader o mais fino possível.

| Camada | Arquivos | Equivalente em Spring | Como é testado |
|---|---|---|---|
| Pura | `ri_core`, `ri_cycle`, `ri_settings`, `ri_i18n` | classes de domínio/serviço sem framework | `busted` no PC |
| Shell | `main`, `ri_menu`, `ri_screensaver`, `ri_scheduler` | controllers, adapters e `@Configuration` | emulador e Kindle real |

Os módulos puros recebem tudo de fora (sistema de arquivos, gerador aleatório,
repositório de configurações). É o mesmo que injetar dependências pelo
construtor. Nos testes, você passa um fake no lugar.

## Mapa dos arquivos

| Arquivo | Papel |
|---|---|
| `_meta.lua` | Metadados do plugin (nome completo, descrição, versão), como um `application.yml`. |
| `main.lua` | Ponto de entrada. Monta os objetos (a "composition root", como a classe `@SpringBootApplication`) e recebe os eventos do KOReader. |
| `ri_settings.lua` | Lê e grava as configurações com tipos e valores padrão. Funciona como um repositório. |
| `ri_core.lua` | Lógica pura: listar imagens, sortear, validar intervalo e decidir se deve agendar. |
| `ri_cycle.lua` | A sequência de um "ciclo de despertar": sortear, mostrar, reagendar, dormir. |
| `ri_i18n.lua` | Lê arquivos `.po` e traduz textos. Português do Brasil, com inglês como fallback. |
| `ri_menu.lua` | Menu em Ferramentas e o item novo em Tela de descanso > Papel de parede. |
| `ri_screensaver.lua` | Intercepta `Screensaver.show` e desenha a imagem. |
| `ri_scheduler.lua` | Agenda o alarme RTC, ou um timer comum enquanto o Kindle carrega. |
| `l10n/` | Traduções (`.pot` é o modelo em inglês, `.po` é a tradução). |
| `spec/` | Testes do `busted` (o JUnit do Lua). |

## Quem cria o quê

`main.lua` chama `build()` uma única vez e guarda o resultado na variável
`shared`. É o equivalente a um singleton. O KOReader cria uma instância do
plugin para o gerenciador de arquivos e outra para o leitor, e as duas usam o
mesmo `shared`.

```
main.build()
 ├─ I18N.forSettings(...)    -> função de tradução
 ├─ Settings.new(store)      -> acesso às configurações
 ├─ Scheduler.new({...})     -> alarme RTC / timer de carregamento
 ├─ Screensaver.new({...})   -> troca da imagem de descanso
 ├─ Menu.new({...})          -> menus
 └─ saver:install()          -> embrulha Screensaver.show
```

## O ciclo de despertar

Este é o fluxo principal. Leia nesta ordem para entender o projeto.

1. **Antes de dormir.** O KOReader dispara `RandomImage:onSuspend()`.
   O plugin chama `scheduler:refresh()`, que consulta `Core.shouldSchedule`
   e registra um único alarme RTC no `WakeupMgr`.
2. **O alarme dispara.** O callback `Scheduler:onAlarm()` marca
   `cycle_pending = true` e chama `toggleSuspend()` para simular o
   despertar. O Kindle não sai do suspend sozinho nesse fluxo.
3. **O aparelho "acorda".** O KOReader dispara `RandomImage:onResume()`.
   Se `consumeCyclePending()` retornar `true`, o plugin roda
   `shared.runCycle(true)`. Se não, o usuário acordou o aparelho, então o
   plugin cancela o alarme para não suspender o aparelho em uso.
4. **`Cycle.run(deps)`** executa a sequência em `ri_cycle.lua`:
   - lê o estado (bateria, carregador, intervalo);
   - se a bateria está abaixo do limite e não está carregando, não mostra
     nada, não reagenda e volta a dormir;
   - caso contrário, `pick` e `show` escolhem e exibem a imagem, e
     `schedule` agenda o próximo alarme;
   - se `user_woke()` for verdadeiro, fica acordado; senão chama `suspend()`.
5. **Mostrar a imagem.** `Saver:showRandom()` lista as imagens
   (`Core.listCandidates`), sorteia uma que carregue (`Core.pickLoadable`),
   monta o widget e o exibe. Se já existe uma tela de descanso visível,
   troca a imagem no lugar (`_swapInPlace`).

Cada passo do ciclo roda dentro de `pcall`. Se algo falhar, o erro é
registrado e o ciclo continua até o `suspend`. Isso evita que o Kindle fique
acordado até descarregar a bateria.

Para entender por que o ciclo espera `Device.screen_saver_mode` ficar falso
e por que o callback do alarme nunca agenda o próximo, veja
[wake-cycle.md](wake-cycle.md) (em inglês).

### Enquanto carrega

O Kindle não entra em suspensão profunda ligado ao carregador, então o RTC
nunca dispararia. Nesse caso `Scheduler:schedule` usa um timer comum
(`UIManager:scheduleIn`) e segura `PluginShare.pause_auto_suspend`. Quando o
timer dispara, `runCycle(false)` troca a imagem sem suspender.

## Como o plugin entra no KOReader

O KOReader não tem um ponto de extensão para este caso, então o plugin
embrulha funções existentes (o mesmo que um proxy/AOP em Spring):

- `Screensaver.show` é substituída por uma função que verifica
  `screensaver_type == "randomimage"`. Se for, o plugin assume. Se não, chama
  a função original sem alterar nada (`Saver:install`).
- O menu Papel de parede é montado por `dofile("screensaver_menu.lua")`.
  `Menu:patchWallpaperMenu` troca `dofile` uma única vez (protegido por
  `self.dofile_original`) e o embrulho **permanece instalado**, porque o
  KOReader recarrega `screensaver_menu.lua` a cada novo menu do leitor ou do
  gerenciador de arquivos. O embrulho devolve todos os valores da função
  original, e a inserção é idempotente (o item tem `randomimage_item = true`,
  então uma lista que já o contém não recebe um segundo). O item entra logo
  depois do último item de rádio do trecho inicial da lista (depois do item de
  outro plugin, como o MyFriendPet, se ele já estiver lá), e o `separator`
  passa do antigo último item de rádio para o nosso, para o divisor ficar
  embaixo do grupo todo. Sem trecho inicial de rádios, o item vai ao fim.
  Antes ele ia sempre ao fim e caía na página 2, depois de "Custom cover
  images".
- O menu Ferramentas é ordenado por `Menu.insertInOrder`, que coloca o id
  na lista `tools` de `reader_menu_order` e `filemanager_menu_order`, no lugar
  do divisor que vem antes de `"more_tools"`. Se o layout for inesperado, nada
  muda e vale o `sorting_hint = "tools"`, que deixa o item no fim do menu.

## Guia rápido de Lua para quem vem de Java/Kotlin

| Em Lua | Equivalente aproximado |
|---|---|
| `local M = {}` ... `return M` | Um módulo/objeto singleton. O que entra na tabela `M` é público. O que é `local` fica privado ao arquivo. |
| `require("ri_core")` | `import`, com cache: o arquivo roda uma vez. |
| tabela `{ a = 1, 2, 3 }` | `Map`, `List` e objeto ao mesmo tempo. |
| `nil` | `null`. Também é o valor de uma chave ausente. |
| só `nil` e `false` são falsos | `0` e `""` contam como verdadeiros. |
| índices começam em 1 | `list[1]` é o primeiro elemento. `#list` é o tamanho. |
| `function M.f(x)` | método estático. |
| `function M:f(x)` e `obj:f(x)` | método de instância. Os dois pontos passam `self` (o `this`) como primeiro argumento. |
| `setmetatable({}, Classe)` com `Classe.__index = Classe` | `new Classe()`. A metatabela faz o papel da herança/classe. |
| `pcall(f, ...)` | `try/catch`. Retorna `ok, resultado_ou_erro`. |
| `error("msg")` | `throw`. |
| `a and b or c` | operador ternário (com cuidado se `b` puder ser falso). |
| `...` | `vararg`. |
| `---@param`, `---@return`, `---@class` | KDoc/Javadoc. São lidos pelo LuaLS (o language server do VS Code e do Kiro). |
| `~=` | `!=`. |
| `..` | concatenação de strings (`+` em Java). |
| `busted`, `describe`, `it` | JUnit/Kotest. |

## Como rodar os testes

```
busted
```

O arquivo `.busted` na raiz já configura as pastas e o padrão `_spec`.

## Onde olhar primeiro

1. `ri_cycle.lua`: tem 85 linhas e mostra a sequência completa.
2. `ri_core.lua`: regras de negócio, todas puras.
3. `main.lua`, função `build()`: quem depende de quem.
4. `ri_scheduler.lua`: a parte mais delicada, por causa do RTC e do
   carregador.
