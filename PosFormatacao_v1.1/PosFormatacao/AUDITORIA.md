# Auditoria técnica — Pós-Formatação 1.0.0 → 1.1.0

Data: 18/12/2026

## Como a auditoria foi feita (e o que ela NÃO cobre)

A revisão foi feita linha a linha sobre todo o projeto: `PosFormatacao.ps1`, `catalogo.json`, os arquivos `.bat` e a documentação.

**Limitação importante:** o ambiente da auditoria é Linux, sem Windows e sem PowerShell. Por isso **nenhuma funcionalidade foi executada em Windows durante a auditoria**. Não foram feitos instalações reais, comandos de manutenção, leitura de discos nem geração do `.exe`. Os testes práticos foram preparados em `Testes\Executar-Testes.bat` e devem ser executados por você num Windows 10 e num Windows 11 (de preferência em máquina virtual ou de bancada). Nenhum resultado abaixo foi simulado.

O projeto 1.0.0 original foi preservado. Nenhuma funcionalidade foi removida e a identidade visual foi mantida.

---

## 1. Problemas encontrados e corrigidos

| # | Problema | Causa | Correção |
|---|---|---|---|
| 1 | Em redes com proxy, Chrome, Office e Winget eram bloqueados com "Sem internet" mesmo havendo acesso | O teste de internet usava só conexão TCP direta | Nova tentativa via HTTP pelo proxy do sistema, com as credenciais do Windows |
| 2 | SFC com "reparo do sistema pendente" não era reconhecido | A expressão procurava "reparo pendente", mas a mensagem real é "reparo **do sistema** pendente"; além disso, a regra vinha depois de regras genéricas | Expressão corrigida e colocada em primeiro lugar, com sinalização de reinicialização |
| 3 | DISM com código 3010 (concluído, requer reinicialização) era tratado como **erro** | O código não estava mapeado e caía na regra genérica de falha | Código 3010 tratado como sucesso com reinicialização, também como regra geral para todos os comandos |
| 4 | Reinicialização necessária era detectada só por palavras no texto | Não havia campo estruturado | Campo `reiniciar` no catálogo (SFC com reparo, DISM 3010, CHKDSK agendado), propagado ao resumo final |
| 5 | Execução duplicada ou simultânea possível | "Abrir no console" podia iniciar DISM/SFC enquanto a fila executava outro; um instalador já aberto manualmente podia ser iniciado de novo | Bloqueio de "Abrir no console" com a fila ativa; verificação de processos conflitantes (DISM, DismHost, SFC, CHKDSK, Winget) antes de executar; verificação de instalador já em execução (mesmo caminho) |
| 6 | Barra de progresso do CHKDSK oscilava | Era lido o percentual do **estágio**, não o **total** | Prioridade para "Total: N%" |
| 7 | Saída do Winget podia poluir o registro | Sequências ANSI e caracteres de controle (backspace do spinner) não eram removidos | Filtragem de ANSI e caracteres de controle |
| 8 | Operações sensíveis sem autorização explícita | "Agendar CHKDSK na reinicialização" (verificação longa no boot) e arquivos **não catalogados** rodavam como administrador sem confirmação | Confirmação obrigatória, com o tipo e o modo do instalador; o "Executar tudo" avisa quantos arquivos não catalogados serão executados |
| 9 | Em notebooks 1366×768 com escala de 125%, o rodapé (botões Executar/Cancelar) ficava **fora da tela** | Janela com 830 px de altura e altura mínima de 660 px, maior que a área útil (~614 px) | Janela limitada à área útil da tela, mínimos reduzidos, rolagem horizontal nas listas |
| 10 | O log gravava o nome do usuário | Dado desnecessário | Removido (fica apenas o nome do computador) |
| 11 | Usuário sem privilégios podia criar arquivos em `C:\ProgramData\PosFormatacao` (ex.: um `config.json` apontando para outra pasta) | Permissões herdadas do ProgramData | Na criação da pasta, a ferramenta passa a permitir escrita só a Administradores e SYSTEM (por SID, independente do idioma). Pastas criadas pela versão 1.0 mantêm as permissões antigas |
| 12 | Se a saída do SFC não viesse em UTF-16, o texto ficaria ilegível | A codificação UTF-16 era forçada | A UTF-16 passa a ser só preferência, confirmada pelo primeiro bloco lido; caso contrário, detecção automática |
| 13 | "Copiar tudo" no registro podia gerar erro não tratado | A área de transferência pode estar bloqueada por outro programa | Tratamento de exceção com mensagem |
| 14 | "Verificar Winget" podia enfileirar verificações repetidas | Sem checagem da fila | Evita duplicidade e informa quando a verificação vai esperar a fila |
| 15 | O script não funcionaria compilado como `.exe` | Dependia de `$PSScriptRoot` e do relançamento via `powershell.exe -File` | Detecção de modo executável: pasta do `.exe` como raiz e elevação do próprio executável |
| 16 | Análise da pasta lenta em pastas de rede | Lia 4 MB de cada instalador | Reduzido para 2 MB (as assinaturas ficam no início do arquivo) |
| 17 | Interpretação de resultados não testável isoladamente | A lógica ficava dentro da execução | Extraída para `Resolve-MaintResult`, sem mudança de comportamento, e coberta pelos testes |

## 2. Funcionalidades da lista de auditoria que não existiam (implementadas)

A versão 1.0 foi construída a partir da primeira solicitação, que não pedia estes itens. Eles foram **adicionados**, sem substituir nada:

| Funcionalidade | Implementação |
|---|---|
| Diagnóstico de HDs e SSDs | Nova aba **Discos (SMART)**, somente leitura |
| Consulta SMART | Atributos ATA via WMI `root\wmi` (5, 9, 177, 190, 194, 197, 198, 199, 202, 231, 233), limites do fabricante e previsão de falha |
| Temperatura e desgaste | `Get-StorageReliabilityCounter` (NVMe/SATA) com alternativa pelos atributos SMART (estimado) |
| Identificação de possíveis falhas | Classificação Saudável / Atenção / Crítico, com o motivo de cada alerta (critérios no LEIA-ME) |
| Relatórios | Relatório HTML da sessão (sistema, programas, manutenção, discos, ocorrências) |
| Histórico das operações | `historico.jsonl` permanente, aba **Histórico e relatórios**, exportação CSV |
| Geração do executável | `Gerar-Executavel.ps1` (PS2EXE: x64, STA, sem console, pede administrador) |
| Testes práticos | `Testes\Executar-Testes.bat`: testes não destrutivos das funções reais no Windows |

## 3. Verificações sem problemas encontrados

- **Funções duplicadas:** nenhuma (73 funções no script principal, todas com nomes únicos).
- **Dependências externas:** nenhuma para uso; só o PS2EXE para gerar o `.exe`.
- **Comandos e parâmetros:**
  - `sfc /scannow`, `DISM /Online /Cleanup-Image /RestoreHealth`, `chkdsk C: /scan`, `ipconfig /flushdns` e `fsutil dirty set C:` são válidos no Windows 10 e 11.
  - `winget upgrade --all --silent --accept-source-agreements --accept-package-agreements` é válido; `--disable-interactivity` só é acrescentado na versão 1.4 ou posterior.
  - Comandos executados como administrador, aguardando o término, com o código de retorno interpretado.
- **Proteção dos instaladores:** os arquivos são abertos só para leitura (`FileAccess.Read`) e executados diretamente. Nada é copiado, movido, desbloqueado ou gravado na pasta. O teste automático confirma isso por hash SHA-256.
- **Interface:** todos os 55 controles nomeados no XAML estão registrados e todos os botões têm ação (verificação cruzada automática). O trabalho roda numa thread separada, então a janela não trava durante operações longas.

## 4. Testes

### Executados neste ambiente (sem Windows)

| Teste | Resultado |
|---|---|
| XAML é XML válido; os 55 controles do XAML correspondem aos usados pelo código | Passou |
| Balanceamento de `{}`, `()` e `[]` nos 3 scripts PowerShell | Passou |
| Toda função chamada está definida ou é cmdlet do Windows | Passou |
| `catalogo.json` válido; todas as expressões regulares compilam | Passou (validado com o motor de regex do Python, compatível com as expressões usadas) |
| Nenhuma saída solta no nível principal (geraria caixas de mensagem no `.exe`) | Passou |
| Identificação dos 6 arquivos fornecidos (versão, fabricante, tipo de instalador) | Passou (feito na versão 1.0 a partir dos arquivos reais) |

### Não executados: dependem do Windows

Todos estes foram preparados em `Testes\Executar-Testes.bat`, exceto os marcados como manuais:

- Análise sintática pelo próprio PowerShell. O download do PowerShell para Linux foi bloqueado pela política deste ambiente.
- Abertura da interface e aparência visual.
- Instalação real dos 5 programas e execução do Coletor Geagro (**manual**).
- Execução real de SFC, DISM, CHKDSK e Winget upgrade (**manual**).
- Captura e codificação da saída dos comandos em pt-BR.
- Leitura de SMART, temperatura e desgaste em HD SATA, SSD SATA e SSD NVMe.
- Geração e execução do `.exe` (**manual**).
- Compatibilidade prática no Windows 10 e no Windows 11.

## 5. Limitações conhecidas

- **Office:** sem modo silencioso confiável (instalador online com janela própria).
- **Chrome e Office:** dependem de internet.
- **SMART:** discos USB, controladoras RAID e alguns drivers não expõem SMART ao Windows; os campos aparecem como "—". O SMART detalhado por atributo vem do WMI e cobre principalmente SATA; para NVMe, a temperatura e o desgaste vêm dos contadores de confiabilidade do Windows.
- **Desgaste de SSD SATA:** estimado pelo atributo do fabricante (cada fabricante usa um atributo diferente).
- **Histórico:** fica no próprio computador (ProgramData), por isso só mostra o que foi feito nesse computador.
- **Executável PS2EXE:** pode ser sinalizado por antivírus. O `Iniciar.bat` continua sendo a forma principal de uso.
- **Fechar a ferramenta no meio de uma tarefa:** os processos já iniciados continuam até terminar; a ferramenta avisa antes de fechar.

## 6. Situação final

Código revisado e corrigido, com as novas funcionalidades implementadas. **Ainda não está aprovado para uso profissional:** falta a validação prática no Windows. Recomendação:

1. Rode `Testes\Executar-Testes.bat` num Windows 10 e num Windows 11 e confira se não há "FALHOU".
2. Faça um ciclo completo numa VM recém-formatada: Executar tudo → conferir os programas instalados → Discos → Relatório.
3. Envie o arquivo `Testes_*.txt` e o log da sessão em caso de qualquer falha.
