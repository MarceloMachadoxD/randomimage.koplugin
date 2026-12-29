# RandomImage para KOReader
Read in English: [README.md](README.md)

RandomImage é um plugin do [KOReader](https://koreader.rocks) para Kindle. Enquanto o Kindle está em repouso, ele desperta o aparelho com o relógio de tempo real (RTC), troca a imagem da tela de descanso por uma imagem aleatória de uma pasta escolhida por você e coloca o aparelho para dormir novamente. A tela não é ligada para você durante esse ciclo.

**Nenhuma rede é usada.** O Wi-Fi nunca é ligado, e suas imagens são apenas lidas, nunca modificadas.

<p align="center">
  <img src="docs/images/sleep-strip.jpg" width="360" alt="Tela de descanso de um Kindle com uma foto aleatória e, embaixo, a barra de status: o gato do MyFriendPet, as quatro necessidades em barras, a dica Evo 29 por cento e a bateria em 92 por cento com a hora">
  <br>
  <em>A tela de descanso com a barra de status: o pet, as quatro necessidades, a dica de evolução e o nível da bateria com a hora da leitura. A captura usa a interface em inglês.</em>
</p>

O plugin foi testado apenas no **Kindle de 10ª geração (2019, tela de 6")**. Ele pode funcionar em outros aparelhos com suporte a RTC, mas isso não foi verificado.

## Recursos
- Escolhe uma imagem aleatória da sua pasta a cada despertar. Não repete a imagem anterior quando há mais de uma disponível.
- Formatos suportados: png, jpg, jpeg, bmp, gif, webp (sem diferenciar maiúsculas de minúsculas).
- Busca opcional em subpastas.
- Intervalos de atualização predefinidos e um valor personalizado.
- Interrompe os despertares agendados quando a bateria está baixa (padrão 20%).
- Ação "Trocar imagem agora" para testes.
- Barra de status opcional sobre a imagem, com o nível da bateria e, se você usa o plugin [MyFriendPet](https://github.com/MarceloMachadoxD/myfriendpet.koplugin), o seu pet.
- Menus em inglês (padrão) e português do Brasil.

## Instalação
Baixe o `randomimage.koplugin-v<versão>.zip` na aba Releases do repositório no GitHub e extraia. Você terá a pasta `randomimage.koplugin`. Depois:

1. Copie a pasta `randomimage.koplugin` para o seu Kindle em:

   ```
   /mnt/us/koreader/plugins/randomimage.koplugin
   ```

2. Reinicie o KOReader.

## Como usar
1. Abra **Configurações > Tela > Tela de descanso > Papel de parede** e selecione **Imagem aleatória da pasta (temporizada)**. Se ainda não houver pasta definida, o plugin mostra "Escolha primeiro uma pasta de imagens". Selecionar qualquer outro papel de parede desativa o plugin e cancela o alarme.
2. Abra **Imagem aleatória** no menu Ferramentas. Ele contém:
   - **Pasta de imagens**: escolha a pasta com suas imagens.
   - **Incluir subpastas**: busca também dentro das subpastas.
   - **Intervalo de atualização**: **1 hora**, **3 horas**, **6 horas**, **12 horas (recomendado, economiza bateria)**, **24 horas (recomendado, economiza bateria)** ou **Personalizado (minutos)...** (janela **Intervalo personalizado (minutos)**).
   - **Ativar atualização temporizada**: liga ou desliga os despertares agendados.
   - **Parar abaixo do nível de bateria**: abre **Nível de bateria (%)** (padrão 20).
   - **Barra de status**: a barra de bateria e o pet (veja [Barra de status](#barra-de-status)).
   - **Trocar imagem agora**: troca a imagem imediatamente e não coloca o Kindle para dormir.
3. Bloqueie o Kindle. Ele desperta no horário agendado, troca a imagem e volta a dormir.

### Intervalo de atualização
O padrão é **12 horas**. **12 horas** e **24 horas** são recomendados porque cada despertar consome bateria. Os intervalos menores (1, 3 e 6 horas) estão disponíveis se você aceitar o gasto maior de bateria.

Para um **valor personalizado**, informe minutos inteiros (mínimo 5, porque o Kindle descarta alarmes menores). Valores abaixo de 60 minutos são aceitos com o aviso "Intervalos curtos descarregam a bateria mais rápido." Valores inválidos mostram "Digite um número inteiro de minutos, 5 ou mais." e o intervalo anterior é mantido.

### Bateria
Os despertares agendados são interrompidos quando a bateria está abaixo do nível configurado (padrão 20%), a menos que o Kindle esteja carregando. Depois que você desperta o Kindle com bateria suficiente, o agendamento é retomado.

### Compatibilidade
Os despertares agendados exigem suporte a RTC. Em um aparelho sem esse suporte, o plugin mostra "Os despertares agendados não estão disponíveis neste dispositivo" no menu e não registra nenhum alarme.

## Barra de status
Uma barra é desenhada sobre a imagem, no rodapé ou no topo da tela. Ela não redimensiona a imagem. Mostra o nível da bateria e, se você ligar, o seu pet do plugin [MyFriendPet](https://github.com/MarceloMachadoxD/myfriendpet.koplugin): o monstro, as quatro necessidades em barras (Fome, Humor, Energia, Banho) e um ! quando o pet precisa de cuidado.

Opções em **Imagem aleatória > Barra de status**:

- **Mostrar barra de bateria**: ligada por padrão.
- **Mostrar o pet na barra**: desligada por padrão.
- **Mostrar hora da leitura**: acrescenta a hora em que a bateria foi lida. A barra é desenhada a cada despertar, então o nível é o daquele momento. Desligada por padrão.
- **Posição da barra**: **Topo** ou **Rodapé** (padrão).
- **Altura da barra (%)**: de 5 a 15 por cento da altura da tela (padrão 9, cerca de 72 px em uma tela de 600x800). Só com a bateria, a barra tem metade da altura. Se a altura for pequena demais para o pet, só a bateria aparece.
- **Dica de evolução**: quanto a barra diz sobre a mudança do pet. **Desligada**, **Só quando pronto** (padrão) ou **Com progresso**.

### Dica de evolução
Quando o pet está para mudar, um texto curto aparece ao lado do desenho do pet, junto do !. A palavra é **Evo** quando o monstro tem uma próxima forma para evoluir, e **Novo** quando ele está na última forma da família e um novo monstro está chegando. Em inglês as palavras são **Evo** e **New**.

- **Desligada** (en: Off): nenhum texto.
- **Só quando pronto** (en: Only when ready, padrão): o texto aparece só quando a mudança está pronta, como a palavra seguida de exclamação: **Evo!** ou **Novo!**. Significa que você pode abrir o pet e deixar a mudança acontecer.
- **Com progresso** (en: With progress): o mesmo **Evo!** ou **Novo!** quando está pronto e, antes disso, a palavra com o progresso em porcentagem, por exemplo **Evo 60%**.

A opção de menu é **Dica de evolução** (en: Evolution hint), dentro de **Barra de status**, e vale na próxima vez que uma imagem for desenhada. O texto não muda a altura da barra. Ele tira largura das barras de necessidade apenas enquanto aparece. Quando as barras ficariam estreitas demais, a dica é a primeira coisa a sair, antes do desenho do pet e antes do próprio pet, e uma linha começando com `RandomImage: strip:` é escrita no log. Um valor de evolução ausente ou inválido vindo do MyFriendPet remove apenas a dica.

### Usando com o MyFriendPet
O pet exige apenas o [MyFriendPet](https://github.com/MarceloMachadoxD/myfriendpet.koplugin) instalado. O RandomImage só lê o status somente leitura que o MyFriendPet publica na tabela `pluginshare` do KOReader (`pluginshare.myfriendpet`, contrato versão 1, função `getStatus()`). Usa `version`, `needs`, `pose`, `sleeping`, `needs_care`, `departed`, `evolution` e `sprite`, ignora qualquer outro campo e nunca altera o pet. O pet não precisa ser o papel de parede escolhido.

Quando o status falta ou é inválido, quando o pet foi embora ou quando o desenho é inválido, a barra volta para a bateria (ou para uma carinha em texto, no caso do desenho) e escreve no log uma linha que começa com `RandomImage: strip:`. Nenhuma rede é usada.

## Preparando as imagens (opcional)
O KOReader redimensiona e converte cada imagem a cada despertar. Converter uma vez no PC deixa cada despertar mais leve, melhora a qualidade e gera arquivos bem menores. O `scripts/convert-images.ps1` (neste repositório, não no zip da release) grava um PNG em cinza por imagem, no tamanho da tela do Kindle de 10ª geração (600×800, 16 tons de cinza, dithering Floyd-Steinberg).

```powershell
.\scripts\convert-images.ps1 -InputFolder "C:\Imagens\Kindle"
```

O resultado vai para `C:\Imagens\Kindle\kindle-ready`. As originais nunca são alteradas. Copie os PNG para a pasta de imagens do Kindle. Rodar o script de novo converte só as imagens novas ou alteradas.

Não é preciso instalar nada. Se o [ImageMagick](https://imagemagick.org) estiver instalado (`winget install ImageMagick.ImageMagick`), o script o usa automaticamente: a qualidade fica um pouco melhor e ele também lê webp, heic e avif. Sem ele, esses formatos são pulados e listados no resumo.

| Opção | Padrão | Efeito |
|---|---|---|
| `-Mode Auto\|Fill\|Fit` | `Auto` | Auto: retrato preenche a tela (corta o centro), paisagem cabe com bordas. |
| `-Rotate` | desligado | Gira imagens em paisagem 90° para usar a tela toda. |
| `-Background White\|Black` | `White` | Cor das bordas e do fundo de imagens transparentes. |
| `-Dither FloydSteinberg\|None` | `FloydSteinberg` | Degradês suaves na tela e-ink. |
| `-Width` / `-Height` | `600` / `800` | Outras telas de Kindle. |
| `-OutputFolder` | `<entrada>\kindle-ready` | Onde os PNG são gravados. |
| `-Engine Auto\|Builtin\|ImageMagick` | `Auto` | Força um motor. |
| `-Force` | desligado | Converte de novo mesmo se já estiver atualizado. |

Se o PowerShell bloquear o script, rode com `powershell -ExecutionPolicy Bypass -File .\scripts\convert-images.ps1 ...`.

## Idioma e tradução
O plugin segue o idioma configurado no KOReader. O inglês é o idioma base. O português do Brasil (pt-BR) vem incluído como tradução. Em qualquer outro idioma, ou para um texto sem tradução, o plugin mostra o inglês.

As traduções ficam em `l10n/`:

    l10n/templates/koreader.pot    modelo com todos os textos em inglês
    l10n/pt_BR/koreader.po         tradução para português do Brasil

## Para desenvolvedores

### Testes
A lógica pura é coberta por testes `busted` em `spec/`. As partes que tocam o KOReader precisam do emulador ou de um aparelho real.

**Limitação do emulador.** O emulador do KOReader não tem RTC nem suspensão real. No emulador você pode verificar os menus, o seletor de pasta, a opção de papel de parede e **Trocar imagem agora**. Não é possível testar os despertares agendados ali. Teste-os no Kindle.

**Checklist para o Kindle de 10ª geração**

1. **Teste de 5 minutos** (o mínimo é 5 minutos: o Kindle leva cerca de um minuto depois de bloquear até aceitar um alarme de despertar, então alarmes menores são descartados)
   1. Selecione o papel de parede, escolha uma pasta com pelo menos 3 imagens e defina **Personalizado (minutos)...** como 5.
   2. Bloqueie o Kindle com o botão de energia e espere cerca de 8 minutos.
   3. Desperte o aparelho. A tela de descanso deve mostrar uma imagem diferente da anterior.
   4. Repita uma ou duas vezes para confirmar que a imagem muda e que o Kindle volta a dormir a cada vez.
2. **Botão de energia durante um ciclo**
   1. Com o intervalo de 5 minutos, pressione o botão de energia perto do momento em que o alarme dispara.
   2. O KOReader deve continuar funcionando, o Kindle deve ficar acordado como você pediu e nenhum erro deve aparecer.
   3. Bloqueie novamente e confirme que o próximo ciclo ainda acontece.
3. **Carregando**
   1. Conecte o carregador com o Kindle bloqueado e espere alguns minutos.
   2. A imagem deve continuar mudando no horário (um temporizador é usado durante o carregamento).
   3. Desconecte o carregador e confirme que o teste de 5 minutos ainda funciona.
4. **Verificação de bateria com 12 horas**
   1. Defina o intervalo como **12 horas (recomendado, economiza bateria)**, carregue totalmente e bloqueie o Kindle.
   2. Anote o nível da bateria, deixe por 24 horas e verifique o nível e se a imagem mudou duas vezes.
   3. Compare com o consumo que você tem sem o plugin. Tire o intervalo de 5 minutos antes desta verificação.

Depois dos testes, volte o intervalo para 12 horas.

Guias em inglês: [docs/manual-tests.md](docs/manual-tests.md) (linhas do `crash.log` de um ciclo e o que cada uma indica) e [docs/wake-cycle.md](docs/wake-cycle.md) (por que o ciclo faz polling e o callback do alarme não agenda).

### Releases
O zip de release é gerado por `scripts/release.ps1` (Windows PowerShell 5.1 ou PowerShell 7).

1. Mude `version` em `_meta.lua` e faça o commit.
2. Rode `.\scripts\release.ps1`. Ele roda os testes (pule com `-SkipTests`) e grava `dist/randomimage.koplugin-v<versão>.zip` e um arquivo `.sha256`. O zip contém só os arquivos que o Kindle precisa, dentro de uma única pasta `randomimage.koplugin`.
3. Crie a tag e publique, por exemplo com o GitHub CLI:

   ```
   git tag v<versão>
   git push origin v<versão>
   gh release create v<versão> dist/randomimage.koplugin-v<versão>.zip dist/randomimage.koplugin-v<versão>.zip.sha256 --title "v<versão>" --generate-notes
   ```

   Sem o CLI, crie a release no GitHub e anexe os dois arquivos.

### Portabilidade
O plugin usa apenas APIs do KOReader (`lfs`, `WakeupMgr`, `Powerd`, `UIManager`). Ele não executa comandos de shell (`os.execute`, `io.popen`) nem lê caminhos específicos de um aparelho, o que o mantém portável entre dispositivos com KOReader.

## Licença
Licenciado sob a [GNU Affero General Public License v3.0](LICENSE) (AGPL-3.0). O KOReader também é AGPL-3.0.

### Créditos
A ideia de despertar o Kindle pelo RTC para atualizar a tela de descanso foi inspirada no [WeatherLockscreen](https://github.com/loeffner/WeatherLockscreen), de Andreas Lösel (AGPL-3.0), cujo recurso "Active Sleep" usa a mesma abordagem. O RandomImage foi escrito de forma independente e não inclui código desse projeto.

### Aviso
O RandomImage é um projeto independente. Não é afiliado, endossado nem patrocinado pela Amazon ou pelo projeto KOReader. Kindle é marca registrada da Amazon.com, Inc. KOReader e WeatherLockscreen pertencem aos seus respectivos autores.
