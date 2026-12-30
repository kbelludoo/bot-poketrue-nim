import std/[asyncdispatch, json, os, strutils, strformat, random]
import types, catalog, stealth, supervisor, dashboard, bot, mini_ia

const DefaultAccountsExample = staticRead("accounts.example.json")

proc formatNumber(n: int64): string =
  if n < 1000:
    $n
  elif n < 1_000_000:
    fmt"{(n.float / 1000.0):.1f}k"
  else:
    fmt"{(n.float / 1_000_000.0):.2f}kk"

proc runTicker(sup: Supervisor) {.async.} =
  var tick: int64 = 0
  var miniIa = novaMiniIaPokeTrue()
  var expAnterior: int64 = -1
  var ticksSemMudanca = 0
  while true:
    inc tick

    var totalKills: int64 = 0
    var totalGold: int64 = 0
    var totalExp: int64 = 0
    var somaNivel = 0
    let bots = sup.getBots()

    for b in bots:
      totalKills += b.kills
      totalGold += b.gold
      totalExp += b.exp
      somaNivel += b.currentLevel

    let variacao = if expAnterior < 0: 0.0
                   else: (totalExp - expAnterior).float * 15.0
    if expAnterior >= 0 and totalExp == expAnterior:
      inc ticksSemMudanca
    else:
      ticksSemMudanca = 0
    expAnterior = totalExp
    # Mini IA especialista: ajusta so o intervalo deste log.
    let medidas = MedidasPokeTrue(
      contasAtivas: bots.len.float,
      variacaoExpMin: variacao,
      nivelMedio: if bots.len > 0:
                    somaNivel.float / bots.len.float else: 0.0,
      minutosSemMudanca: ticksSemMudanca.float / 15.0)
    let intervalo = miniIa.intervaloTickerMs(medidas)
    miniIa.registrarResultado(medidas, variacao > 0.0)

    echo fmt"[Console Ticker #{tick}] Contas: {bots.len} | Kills: {totalKills} | PokeDollars: {formatNumber(totalGold)} | Exp: {formatNumber(totalExp)}"
    let jitter = 0.8 + rand(0.4)
    await sleepAsync((intervalo.float * jitter).int)

proc main() =
  echo "================================================================================"
  echo "       ⚡ POKETRUE / POKEBOT NATIVE NIM BOT (ZERO-GC & ALTA PERFORMANCE) ⚡"
  echo "================================================================================"

  catalog.loadCatalog()

  let configPath = "accounts.json"
  var content = ""
  if fileExists(configPath):
    content = readFile(configPath)
  else:
    echo "⚠️ Arquivo accounts.json não encontrado. Criando template padrão..."
    writeFile(configPath, DefaultAccountsExample)
    content = DefaultAccountsExample

  let rootJson = parseJson(content)
  var allConfigs: seq[AccountConfig] = @[]
  if rootJson.kind == JArray:
    for item in rootJson:
      allConfigs.add(parseAccountConfig(item))

  let targetAcc = getEnv("ACCOUNT", "")
  var activeConfigs: seq[AccountConfig] = @[]
  for cfg in allConfigs:
    if not cfg.enabled and cfg.id != targetAcc:
      continue
    if targetAcc.len > 0 and cfg.id != targetAcc:
      continue
    activeConfigs.add(cfg)

  if activeConfigs.len == 0:
    echo "⚠️ Nenhuma conta com 'enabled: true' encontrada em accounts.json."

  let sup = newSupervisor(activeConfigs)
  sup.startAll()

  var port = 3014
  let portEnv = getEnv("PORT", "3014")
  try:
    port = parseInt(portEnv)
  except ValueError:
    port = 3014

  let webServer = newWebServer(sup, port)
  asyncCheck webServer.start()
  asyncCheck runTicker(sup)

  echo fmt"Bot operacional na porta {port}. Pressione Ctrl+C para encerrar."
  runForever()

when isMainModule:
  main()
