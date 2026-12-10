// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Portuguese (`pt`).
class AppLocalizationsPt extends AppLocalizations {
  AppLocalizationsPt([String locale = 'pt']) : super(locale);

  @override
  String get appTitle => 'SwarmBox';

  @override
  String get demoBadge => 'Demo';

  @override
  String get back => 'Voltar';

  @override
  String get sessionsTitle => 'Sessões';

  @override
  String get activityTitle => 'Atividade';

  @override
  String get settingsTitle => 'Configurações';

  @override
  String get sysopAllowAsk => 'permitir?';

  @override
  String get activityButton => 'Atividade';

  @override
  String railLabel(int count, int busy) {
    String _temp0 = intl.Intl.pluralLogic(busy, locale: localeName, other: '$busy ativos', one: '1 ativo');
    return 'AGENTES · $count · $_temp0';
  }

  @override
  String get railAll => 'todas';

  @override
  String agentStatus(String status) {
    String _temp0 = intl.Intl.selectLogic(status, {
      'working': 'trabalhando',
      'blocked': 'bloqueado',
      'done': 'concluído',
      'idle': 'ocioso',
      'error': 'erro',
      'other': 'desconhecido',
    });
    return '$_temp0';
  }

  @override
  String agentWorkingProgress(int progress) {
    return 'trabalhando $progress%';
  }

  @override
  String goalOrigin(String origin) {
    String _temp0 = intl.Intl.selectLogic(origin, {
      'voice': 'voz',
      'typed': 'digitado',
      'studio': 'Studio',
      'cockpit': 'cockpit',
      'cli': 'linha de comando',
      'agent': 'um agente',
      'schedule': 'agendamento',
      'trigger': 'gatilho',
      'other': 'outro lugar',
    });
    return '$_temp0';
  }

  @override
  String goalMeta(String origin, String target, String time) {
    return '$origin · $target · $time';
  }

  @override
  String goalMetaNoTarget(String origin, String time) {
    return '$origin · $time';
  }

  @override
  String get turnSysop => 'Sysop';

  @override
  String timerRunNumber(int run) {
    return 'execução $run';
  }

  @override
  String get timerRunNothingNew => 'nada de novo';

  @override
  String quietRuns(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count execuções, nada de novo',
      one: '1 execução, nada de novo',
    );
    return '$_temp0';
  }

  @override
  String quietRunsLast(String time) {
    return 'última $time';
  }

  @override
  String get quietRunsShow => 'mostrar as execuções';

  @override
  String get timerRunOpen => 'ver o que foi pedido';

  @override
  String get timerRunPrompt => 'O que foi pedido';

  @override
  String get timerRunLate => 'atrasada';

  @override
  String get goalFootQueued => 'Na fila · depois da execução atual';

  @override
  String get goalFootStopped => 'Parado por você';

  @override
  String goalFootFailed(String reason) {
    return 'Falhou · $reason';
  }

  @override
  String goalFailedShort(String code) {
    String _temp0 = intl.Intl.selectLogic(code, {
      'lost': 'o sysop reiniciou',
      'queueFull': 'a fila estava cheia',
      'serviceStopped': 'o sysop foi parado',
      'diskFull': 'o disco da box está cheio',
      'internal': 'um erro dentro do sysop',
      'brainLogin': 'sem login',
      'brainQuota': 'sem cota',
      'brainOverloaded': 'sobrecarregado',
      'brainTimeout': 'sem tempo',
      'brainExit': 'parou de repente',
      'brainError': 'parou com um erro',
      'incomplete': 'não terminou',
      'other': 'veja por quê',
    });
    return '$_temp0';
  }

  @override
  String goalFailedWhy(String code) {
    String _temp0 = intl.Intl.selectLogic(code, {
      'lost': 'O sysop reiniciou enquanto este objetivo rodava, e ele se perdeu.',
      'queueFull': 'Havia objetivos demais na fila, e este foi descartado.',
      'serviceStopped': 'O serviço do sysop foi parado.',
      'diskFull': 'O disco da box está cheio. Libere espaço antes.',
      'internal': 'O sysop teve um erro interno. Os detalhes estão no log dele.',
      'brainLogin': 'O sysop não está logado. Faça login no agente dele na box.',
      'brainQuota': 'O sysop está sem cota.',
      'brainOverloaded': 'O sysop está sobrecarregado. Tente de novo em alguns minutos.',
      'brainTimeout': 'O sysop ficou sem tempo e parou.',
      'brainExit': 'O sysop parou de repente.',
      'brainError': 'O sysop parou com um erro.',
      'incomplete': 'O sysop não terminou: acabou sem a resposta.',
      'other': 'O sysop não conseguiu terminar.',
    });
    return '$_temp0';
  }

  @override
  String get goalFailedTitle => 'Este objetivo falhou';

  @override
  String get goalFailedOpen => 'ver por quê';

  @override
  String get goalSendAgain => 'Enviar de novo';

  @override
  String get goalSendAgainLine => 'O sysop recebe as mesmas palavras, como um novo objetivo';

  @override
  String get goalSentAgain => 'Enviado de novo';

  @override
  String get goalYourWords => 'O que você pediu';

  @override
  String heldAllowIn(String agent) {
    return 'Permitir em $agent?';
  }

  @override
  String get heldAllowOnBox => 'Permitir na box?';

  @override
  String heldCountdownIn(String agent) {
    return '$agent: roda quando o tempo acabar';
  }

  @override
  String get heldCountdownOnBox => 'Roda na box quando o tempo acabar';

  @override
  String risk(String level) {
    String _temp0 = intl.Intl.selectLogic(level, {
      'low': 'risco baixo',
      'medium': 'risco médio',
      'high': 'risco alto',
      'other': 'risco',
    });
    return '$_temp0';
  }

  @override
  String get allow => 'Permitir';

  @override
  String get runNow => 'Rodar agora';

  @override
  String get cancel => 'Cancelar';

  @override
  String get holdToAllow => 'Permitir (segure)';

  @override
  String get failureExpired => 'Terminou antes da sua resposta';

  @override
  String get failureGone => 'Já tinha sido decidido';

  @override
  String get failureRefused => 'A box recusou';

  @override
  String get dockSteer => 'Guiar…';

  @override
  String get dockTell => 'Diga ao sysop…';

  @override
  String get stop => 'Parar';

  @override
  String get speak => 'Falar';

  @override
  String get pointAt => 'Apontar para';

  @override
  String get open => 'Abrir';

  @override
  String get feedEmpty => 'Nada ainda. Diga ao sysop o que você quer que seja feito.';

  @override
  String get feedNoSysop => 'Esta box não tem sysop: instale-o na box com swarmbox-addon install sysop.';

  @override
  String get readOnlyBadge => 'Só leitura';

  @override
  String get failureReadOnly => 'Esta tela só lê a box: decida no Studio';

  @override
  String lensKind(String kind, int index) {
    return '$kind · aba $index';
  }

  @override
  String lensState(String status) {
    String _temp0 = intl.Intl.selectLogic(status, {
      'starting': 'Iniciando',
      'stuck': 'Travado?',
      'working': 'Trabalhando',
      'blocked': 'Bloqueado',
      'done': 'Concluído',
      'idle': 'Ocioso',
      'error': 'Erro',
      'other': 'Desconhecido',
    });
    return '$_temp0';
  }

  @override
  String lensProgressElapsed(int progress, String elapsed) {
    return '$progress% · $elapsed';
  }

  @override
  String durationSeconds(int s) {
    return '${s}s';
  }

  @override
  String durationMinutes(int m, int s) {
    return '${m}min ${s}s';
  }

  @override
  String durationHours(int h, int m) {
    return '${h}h ${m}min';
  }

  @override
  String branchToBase(String branch, String base) {
    return '$branch → $base';
  }

  @override
  String contextState(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'ready': 'contexto',
      'preparing': 'preparando o contexto…',
      'off': 'contexto desligado',
      'other': 'sem contexto',
    });
    return '$_temp0';
  }

  @override
  String askAbout(String agent) {
    return 'Pergunte sobre $agent…';
  }

  @override
  String get tabClosed => 'Esta aba está fechada.';

  @override
  String sessionsBusy(int busy) {
    String _temp0 = intl.Intl.pluralLogic(busy, locale: localeName, other: '$busy ativos', one: '1 ativo');
    return '$_temp0';
  }

  @override
  String filter(String which) {
    String _temp0 = intl.Intl.selectLogic(which, {'agents': 'Agentes', 'shells': 'Shells', 'other': 'Todas'});
    return '$_temp0';
  }

  @override
  String get newAgent => 'Novo agente';

  @override
  String get groupShells => 'SHELLS';

  @override
  String get groupParked => 'PAUSADAS';

  @override
  String age(String unit, int n) {
    String _temp0 = intl.Intl.selectLogic(unit, {'now': 'agora', 'm': '${n}min', 'h': '${n}h', 'other': '${n}d'});
    return '$_temp0';
  }

  @override
  String repoContext(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {'writing': 'escrevendo', 'stuck': 'sem resposta', 'other': 'falhou'});
    return '$_temp0';
  }

  @override
  String rowContext(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'none': 'sem contexto',
      'off': 'contexto desligado',
      'preparing': 'preparando…',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String tabIndex(int index) {
    return 'aba $index';
  }

  @override
  String worktreeWaits(String branch, String base, int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count commits', one: '1 commit');
    return '$branch → $base · $_temp0';
  }

  @override
  String get merge => 'merge';

  @override
  String get wake => 'retomar';

  @override
  String parkedPlace(String place, String continues) {
    String _temp0 = intl.Intl.selectLogic(continues, {'yes': 'continua', 'other': 'do zero'});
    return '$place · $_temp0';
  }

  @override
  String get notYet => 'Ainda não nesta versão';

  @override
  String get sessionsEmpty => 'Nenhuma aba ainda.';

  @override
  String get connectWithCode => 'Conectar a uma box';

  @override
  String get connectAddress => 'Endereço da box';

  @override
  String get connectAddressHint => 'devbox.example.com';

  @override
  String get connectDeviceName => 'Nome deste telefone';

  @override
  String get connectPair => 'Parear';

  @override
  String get connectPairing => 'Pareando…';

  @override
  String get connectCancel => 'Cancelar';

  @override
  String connectPairedOn(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'pareado em $dateString';
  }

  @override
  String get connectRevoked => 'despareado pela box';

  @override
  String get connectCurrent => 'em uso';

  @override
  String get pairBadAddress => 'Isso não é um endereço. Digite o nome do host da box, ou o IP e a porta dela.';

  @override
  String get pairBoxTooOld => 'Esta box ainda pede um código de pareamento. Atualize-a e pareie de novo.';

  @override
  String get pairUnreachable => 'Nada respondeu nesse endereço. A box está ligada, e este telefone está na rede dela?';

  @override
  String get pairNotABox => 'Isso não é uma box pronta para parear. Confira o endereço e atualize a box.';

  @override
  String get pairBusy => 'Tentativas demais. Espere um minuto e tente de novo.';

  @override
  String get pairRefused => 'A box recusou parear este telefone.';

  @override
  String pairFull(String detail) {
    return 'A box não guarda mais telefones. Despareie um que você não usa mais com swarmbox mobile revoke na box e pareie de novo. A box disse: “$detail”';
  }

  @override
  String devicePhone(String platform) {
    return 'Telefone $platform';
  }

  @override
  String get deviceBrowser => 'Navegador';

  @override
  String get deviceComputer => 'Computador';

  @override
  String reachingBox(String name) {
    return 'Conectando a $name…';
  }

  @override
  String get linkReconnecting => 'reconectando';

  @override
  String linkOfflineSince(DateTime time) {
    final intl.DateFormat timeDateFormat = intl.DateFormat.Hm(localeName);
    final String timeString = timeDateFormat.format(time);

    return 'Fora do ar desde $timeString';
  }

  @override
  String get linkNeedsLogin => 'login necessário';

  @override
  String get linkIncompatible => 'atualização necessária';

  @override
  String get connectionTitle => 'Conexão';

  @override
  String get connectionLive => 'Ao vivo';

  @override
  String get connectionConnecting => 'Conectando';

  @override
  String get connectionReconnecting => 'Reconectando';

  @override
  String get connectionNeedsLogin => 'Login necessário';

  @override
  String get connectionIncompatible => 'Incompatível';

  @override
  String connectionLiveLine(String box) {
    return 'Acompanhando $box ao vivo.';
  }

  @override
  String connectionReconnectingLine(String box, int seconds) {
    return 'As telas mostram o que $box disse por último. Nova tentativa em $seconds s.';
  }

  @override
  String connectionConnectingLine(String box) {
    return 'Conectando a $box…';
  }

  @override
  String connectionNeedsLoginLine(String box) {
    return 'Algo na frente de $box pede um login (Cloudflare Access?). Abra o endereço da box num navegador, faça login e tente de novo.';
  }

  @override
  String connectionIncompatibleLine(String box) {
    return '$box e este app não falam a mesma versão. Atualize o app, ou a box.';
  }

  @override
  String get connectionDemoLine => 'A box de demonstração vive no app: nada passa pela rede.';

  @override
  String get connectionStudioLine => 'Lida pelo Web Studio, só leitura.';

  @override
  String get connectionBox => 'Box';

  @override
  String get connectionAddress => 'Endereço';

  @override
  String get connectionDevice => 'Este telefone';

  @override
  String get connectionApi => 'API';

  @override
  String get connectionBoxVersion => 'Versão da box';

  @override
  String get connectionJournal => 'Diário';

  @override
  String get connectionLastLive => 'Última vez ao vivo';

  @override
  String connectionLastLiveAt(DateTime date, DateTime time) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);
    final intl.DateFormat timeDateFormat = intl.DateFormat.Hm(localeName);
    final String timeString = timeDateFormat.format(time);

    return '$dateString, $timeString';
  }

  @override
  String get connectionProblem => 'Último problema';

  @override
  String get connectionOpen => 'Conexão';

  @override
  String get settingsConnection => 'Conexão';

  @override
  String get connectionSignIn => 'Fazer login';

  @override
  String connectionSignInLine(String box) {
    return '$box está atrás do seu login do Cloudflare. Faça login com o código do e-mail, como no Studio.';
  }

  @override
  String get pairSignInUnfinished => 'O login do Cloudflare não terminou. Tente de novo e digite o código do e-mail.';

  @override
  String get dockSend => 'Enviar';

  @override
  String get sending => 'Enviando…';

  @override
  String unable(String why) {
    String _temp0 = intl.Intl.selectLogic(why, {
      'readOnly': 'Esta tela só lê a box',
      'connecting': 'Conectando à box…',
      'offline': 'Fora do ar: nada pode ser enviado até a box voltar',
      'signIn': 'Faça login para enviar qualquer coisa',
      'update': 'Atualize o app para enviar qualquer coisa',
      'noVoice': 'Esta box não tem serviço de voz',
      'other': 'Nada pode ser enviado agora',
    });
    return '$_temp0';
  }

  @override
  String commandFailure(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'expired': 'Terminou antes da sua resposta',
      'gone': 'Já tinha sido decidido',
      'readOnly': 'Esta tela só lê a box: decida no Studio',
      'stepUpNeeded': 'A box quer sua confirmação para isto',
      'sysopDown': 'O sysop não está rodando',
      'busy': 'A aba está ocupada: tente de novo daqui a pouco',
      'dialogOpen': 'Há um diálogo aberto nessa aba: responda a ele primeiro',
      'voiceUnavailable': 'Esta box não tem serviço de voz',
      'duplicate': 'A box já tinha recebido isto',
      'clock': 'O relógio deste telefone não bate com o da box: confira a hora',
      'badSignature': 'A box não reconhece este telefone: pareie-o de novo',
      'unreachable': 'Não deu para alcançar a box: nada foi enviado',
      'unanswered': 'A box não respondeu a tempo: talvez tenha feito. Confira antes de enviar de novo',
      'signIn': 'Faça login de novo para enviar qualquer coisa',
      'noTab': 'Essa aba está fechada',
      'other': 'A box recusou',
    });
    return '$_temp0';
  }

  @override
  String get stepUpCancelled => 'Não enviado: você não confirmou';

  @override
  String get stepUpTitle => 'Confirme exatamente isto';

  @override
  String get stepUpWhy => 'Este aparelho não tem Face ID nem digital: sua confirmação é a verificação.';

  @override
  String get stepUpConfirm => 'Confirmar';

  @override
  String stepUpAllow(String action, String agent) {
    return 'Permitir $action em $agent?';
  }

  @override
  String stepUpAllowOnBox(String action) {
    return 'Permitir $action na box?';
  }

  @override
  String stepUpSend(String keys, String agent) {
    return 'Enviar $keys para o diálogo de $agent?';
  }

  @override
  String get answerInWords => 'Ou responda com suas palavras…';

  @override
  String get questionAnswered => 'Respondida';

  @override
  String get summaryStale => 'a aba mudou desde então';

  @override
  String get summaryHeader => 'O QUE ESTÁ ACONTECENDO';

  @override
  String get summaryNone => 'Nenhum resumo ainda.';

  @override
  String get summaryRefresh => 'Atualizar o resumo';

  @override
  String get summaryAsked => 'Pedido: o resumo chega num instante';

  @override
  String summaryMeta(String age, String cause) {
    return 'sysop · $age · $cause';
  }

  @override
  String summaryCause(String cause) {
    String _temp0 = intl.Intl.selectLogic(cause, {
      'turn': 'turno encerrado',
      'done': 'concluído',
      'blocked': 'bloqueado',
      'cwd': 'pasta nova',
      'asked': 'você pediu',
      'catchup': 'enquanto você estava fora',
      'other': 'atualização',
    });
    return '$_temp0';
  }

  @override
  String ageSeconds(int s) {
    return '${s}s';
  }

  @override
  String ageMinutes(int m) {
    return '${m}min';
  }

  @override
  String ageHours(int h) {
    return '${h}h';
  }

  @override
  String summaryNote(String attention, String agent, String text) {
    String _temp0 = intl.Intl.selectLogic(attention, {
      'waiting': '$agent espera: $text',
      'failed': '$agent falhou: $text',
      'review': '$agent terminou: $text',
      'other': '$agent: $text',
    });
    return '$_temp0';
  }

  @override
  String get screenHeader => 'TELA';

  @override
  String get screenRedacted => 'segredos ocultos';

  @override
  String get screenLoading => 'Lendo a tela…';

  @override
  String get screenEmpty => 'Nada na tela.';

  @override
  String get screenFailed => 'Não deu para ler a tela.';

  @override
  String blockedAsks(String agent) {
    return '$agent pergunta';
  }

  @override
  String get blockedHow =>
      'É o próprio diálogo dele: sua resposta vai para a aba como as suas teclas. O sysop nunca responde a ele.';

  @override
  String get blockedAnswerHint => 'Digite uma resposta…';

  @override
  String get keyEnter => 'Enter';

  @override
  String get keyEsc => 'Esc';

  @override
  String get sentToTab => 'Enviado para a aba';

  @override
  String get voiceListening => 'OUVINDO';

  @override
  String get voiceDiscarding => 'SOLTE PARA DESCARTAR';

  @override
  String get voiceHint => 'Toque em Enviar ao terminar';

  @override
  String voiceOutcome(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'sent': 'Enviado ao sysop',
      'sentToAgent': 'Digitado no terminal do agente',
      'nothingHeard': 'Nada foi ouvido: nada foi enviado',
      'noListener': 'Ninguém está ouvindo: o sysop não está rodando',
      'busy': 'O sysop está ocupado: tente de novo daqui a pouco',
      'busDown': 'O barramento da box caiu: nada foi enviado',
      'unavailable': 'Esta box não tem serviço de voz',
      'noDirect': 'Esta box não consegue transcrever a fala para um agente: fale pelo sysop',
      'tooShort': 'Curto demais: diga algumas palavras e envie',
      'discarded': 'Descartado',
      'denied': 'O acesso ao microfone está desligado para o SwarmBox',
      'noMicrophone': 'Este aparelho não tem microfone',
      'micError': 'O microfone não conseguiu iniciar',
      'failed': 'Não deu para enviar a gravação',
      'other': 'Pronto',
    });
    return '$_temp0';
  }

  @override
  String get voiceDeniedHow =>
      'Permita em Ajustes do telefone → SwarmBox → Microfone, ou nas configurações do site no navegador, e segure Falar de novo.';

  @override
  String voiceTime(int m, String s) {
    return '$m:$s';
  }

  @override
  String get connectTagline => 'Seu sysop e os agentes dele, no seu bolso.';

  @override
  String get connectFineAccess => 'Você entra com o login do Cloudflare da sua box. Sem código.';

  @override
  String get connectDeviceNameOther => 'Nome deste aparelho';

  @override
  String get cubeLabel => 'SwarmBox: um enxame de pixels que forma o cubo do SwarmBox';

  @override
  String headSysop(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'off': 'sysop desligado',
      'idle': 'sysop ocioso',
      'queued': 'sysop na fila',
      'working': 'sysop trabalhando',
      'approval': 'sysop esperando',
      'countdown': 'sysop enviando',
      'done': 'sysop concluiu',
      'stopped': 'sysop parado',
      'failed': 'sysop falhou',
      'other': 'sysop',
    });
    return '$_temp0';
  }

  @override
  String get headNoSysop => 'sem sysop';

  @override
  String activityNeedsYouCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count coisas precisam de você',
      one: '1 coisa precisa de você',
      zero: 'nada precisa de você',
    );
    return 'Atividade, $_temp0';
  }

  @override
  String get quickPoint => 'Apontar o sysop para ele';

  @override
  String get quickUnpoint => 'Parar de apontar para ele';

  @override
  String get quickOpen => 'Abrir a Lens dele';

  @override
  String lensSysopHereToday(int count) {
    return 'O SYSOP AQUI · $count HOJE';
  }

  @override
  String get activityKind => 'o que precisa de você, o que aconteceu hoje';

  @override
  String get activityNeedsYou => 'PRECISA DE VOCÊ';

  @override
  String get activityToday => 'HOJE';

  @override
  String get activitySysop => 'O SYSOP';

  @override
  String get activityEmpty => 'Nada precisa de você, e nada foi pedido ao sysop hoje.';

  @override
  String get activityEmptyHint => 'O que você diz ao sysop, e o que ele faz, aparece aqui.';

  @override
  String get activityNothingNeedsYou => 'Nada precisa de você.';

  @override
  String activityAgentNeeds(String why, String agent) {
    String _temp0 = intl.Intl.selectLogic(why, {
      'blocked': '$agent está bloqueado',
      'waiting': '$agent espera por você',
      'failed': '$agent falhou',
      'other': '$agent',
    });
    return '$_temp0';
  }

  @override
  String get activityDialogOpen => 'o próprio diálogo dele está aberto';

  @override
  String goalState(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'queued': 'na fila',
      'running': 'rodando',
      'waiting': 'espera por você',
      'done': 'concluído',
      'failed': 'falhou',
      'stopped': 'parado',
      'other': 'desconhecido',
    });
    return '$_temp0';
  }

  @override
  String goalLine(String origin, String state) {
    return '$origin · $state';
  }

  @override
  String autonomyName(String level) {
    String _temp0 = intl.Intl.selectLogic(level, {
      'fullAuto': 'Automático total',
      'auto': 'Automático',
      'confirmRisky': 'Confirmar risco',
      'confirmAll': 'Confirmar tudo',
      'other': 'Desconhecida',
    });
    return '$_temp0';
  }

  @override
  String autonomyMeaning(String level) {
    String _temp0 = intl.Intl.selectLogic(level, {
      'fullAuto': 'Tudo roda na hora, e fica registrado.',
      'auto': 'Risco baixo roda na hora, médio depois de alguns segundos; risco alto pergunta a você.',
      'confirmRisky': 'Risco baixo roda depois de alguns segundos; risco médio e alto perguntam a você.',
      'confirmAll': 'Tudo pergunta a você antes.',
      'other': 'A box não disse.',
    });
    return '$_temp0';
  }

  @override
  String autonomyLine(String level) {
    return 'Autonomia: $level';
  }

  @override
  String get settingsBoxSection => 'ESTA BOX';

  @override
  String get settingsAppearance => 'APARÊNCIA';

  @override
  String get settingsSysopSection => 'AUTONOMIA DO SYSOP';

  @override
  String get settingsDeviceSection => 'ESTE APARELHO';

  @override
  String get settingsAboutSection => 'SOBRE';

  @override
  String get settingsName => 'Nome';

  @override
  String get settingsAddress => 'Endereço';

  @override
  String get settingsInTheApp => 'no app';

  @override
  String get settingsAutonomy => 'Autonomia';

  @override
  String get settingsAutonomyWhere => 'Muda na box, nas configurações do sysop no Studio.';

  @override
  String get settingsNoSysop => 'Esta box não tem sysop.';

  @override
  String get settingsDeviceId => 'Aparelho';

  @override
  String get settingsPaired => 'Pareado';

  @override
  String get settingsForget => 'Esquecer esta box';

  @override
  String get settingsForgetLine =>
      'Este aparelho deixa de acompanhar a box. A box o mantém na lista até você removê-lo lá.';

  @override
  String get settingsForgetNotHere => 'A box de demonstração vive no app: não há nada para esquecer.';

  @override
  String forgetTitle(String box) {
    return 'Esquecer $box?';
  }

  @override
  String forgetBody(String box) {
    return 'Este aparelho esquece o pareamento com $box e volta para Conectar. Para voltar, pareie de novo.';
  }

  @override
  String get forgetConfirm => 'Esquecer';

  @override
  String get settingsAppVersion => 'App';

  @override
  String get settingsApiVersion => 'API da box';

  @override
  String get settingsBoxVersion => 'Box';

  @override
  String get dockTellTarget => 'Diga…';

  @override
  String get inboxTitle => 'Caixa de entrada';

  @override
  String get inboxNeedsYouTitle => 'Precisa de você';

  @override
  String get inboxAllClear => 'Tudo em dia';

  @override
  String get inboxAllClearSub => 'Nenhum agente esperando e nenhuma aprovação pendente.';

  @override
  String newUpdatesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count novas', one: '1 nova');
    return '$_temp0';
  }

  @override
  String shellsAndParked(int shells, int parked) {
    return 'Shells ($shells) · Pausadas ($parked)';
  }

  @override
  String get newSessionTitle => 'Nova sessão';

  @override
  String get newShellTitle => 'Novo shell';

  @override
  String get newSessionFirstTask => 'Primeira tarefa';

  @override
  String get newSessionFirstTaskHint => 'ex.: escrever testes de retry do webhook…';

  @override
  String newSessionStartInPlace(String kind, String place) {
    return 'Iniciar $kind em $place';
  }

  @override
  String newSessionOpenShellInPlace(String place) {
    return 'Abrir shell em $place';
  }

  @override
  String get agentTerminalLabel => 'TERMINAL DO AGENTE · ao vivo';

  @override
  String get basicShellPrompt => 'Rodar no shell (ex.: git status, ls)…';

  @override
  String get todayLabel => 'HOJE';

  @override
  String get whileYouWereAway => 'ENQUANTO VOCÊ ESTAVA FORA';

  @override
  String get voiceDiscard => 'Descartar';

  @override
  String get voiceSendArrow => 'Enviar ↑';

  @override
  String get voiceRecordingVisible => 'Gravando · a tela continua visível';

  @override
  String get voiceTranscribing => 'Transcrevendo o áudio com o Whisper…';

  @override
  String sysopChatSub(String box, int repos, int agents) {
    String _temp0 = intl.Intl.pluralLogic(repos, locale: localeName, other: '$repos repos', one: '1 repo');
    String _temp1 = intl.Intl.pluralLogic(agents, locale: localeName, other: '$agents agentes', one: '1 agente');
    return '$box · $_temp0 · $_temp1';
  }

  @override
  String get sysopCoordinateHint => 'Coordene agentes ou worktrees…';

  @override
  String sysopMultiAgentSummary(int busy, int done) {
    String _temp0 = intl.Intl.pluralLogic(busy, locale: localeName, other: '$busy ativos', one: '1 ativo');
    String _temp1 = intl.Intl.pluralLogic(done, locale: localeName, other: '$done concluídos', one: '1 concluído');
    return '$_temp0 · $_temp1';
  }

  @override
  String sysopNeedsAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count itens precisam de você na Caixa de entrada.',
      one: '1 item precisa de você na Caixa de entrada.',
    );
    return '$_temp0';
  }

  @override
  String get shellLabel => 'shell';

  @override
  String timelinePill(String cause) {
    String _temp0 = intl.Intl.selectLogic(cause, {
      'turn': 'Turno encerrado',
      'done': 'Concluído',
      'blocked': 'Bloqueado',
      'cwd': 'Pasta nova',
      'asked': 'Você pediu',
      'catchup': 'Enquanto fora',
      'other': 'Atualização',
    });
    return '$_temp0';
  }

  @override
  String timelineStepPill(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'running': 'Sysop · rodando',
      'failed': 'Sysop · falhou',
      'other': 'Sysop',
    });
    return '$_temp0';
  }

  @override
  String get permissionInTerminal => 'Pedido de permissão no terminal';

  @override
  String get deny => 'Negar';

  @override
  String get moreKeys => 'Mais teclas';

  @override
  String catchUpSince(int count, String time) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count atualizações desde $time:',
      one: '1 atualização desde $time:',
    );
    return '$_temp0';
  }

  @override
  String catchUpMeta(String time) {
    return '$time · enquanto você estava fora';
  }

  @override
  String get yesterdayLabel => 'ONTEM';

  @override
  String get keyTab => 'Tab';

  @override
  String get keyCtrlC => 'Ctrl+C';

  @override
  String get keyLeft => 'Esquerda';

  @override
  String get keyUp => 'Cima';

  @override
  String get keyDown => 'Baixo';

  @override
  String get keyRight => 'Direita';

  @override
  String terminalTypeAgent(String agent) {
    return 'Digite para $agent…';
  }

  @override
  String operatorWatching(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Observando $count agentes',
      one: 'Observando 1 agente',
    );
    return '$_temp0';
  }

  @override
  String get workspacesLabel => 'WORKSPACES';

  @override
  String get newConversationTooltip => 'Nova conversa';

  @override
  String get sysopResetTitle => 'Nova conversa com o Sysop?';

  @override
  String get sysopResetBody => 'Começa uma sessão nova do Sysop. Os agentes em execução continuam abertos.';

  @override
  String get sysopResetConfirm => 'Nova conversa';

  @override
  String get sysopResetDone => 'Nova conversa com o Sysop iniciada';

  @override
  String get mergeConflictTitle => 'Conflito de merge';

  @override
  String mergeConflictBody(String branch, String base) {
    return '$branch → $base tem conflitos; nada foi alterado.';
  }

  @override
  String get mergeConflictEscalate => 'Resolver com o Sysop';

  @override
  String mergedInto(String branch, String base) {
    return 'Merge de $branch em $base feito';
  }

  @override
  String wokeParked(String title) {
    return '$title retomada';
  }

  @override
  String get voiceUndo => 'Desfazer';

  @override
  String get voiceRetry => 'Tentar de novo';

  @override
  String connectForgetBox(String box) {
    return 'Esquecer $box';
  }

  @override
  String get languageSection => 'IDIOMA';

  @override
  String get languageTitle => 'Idioma';

  @override
  String get languageAppLanguage => 'Idioma do app';

  @override
  String get languageSystem => 'Sistema';

  @override
  String languageSystemNamed(String language) {
    return 'Sistema ($language)';
  }

  @override
  String get languageEnglish => 'English';

  @override
  String get languagePortuguese => 'Português (Brasil)';

  @override
  String languageNote(String picker) {
    String _temp0 = intl.Intl.selectLogic(picker, {
      'ios': 'Escolhido nos Ajustes do iPhone, como em qualquer app.',
      'android': 'Escolhido em Idiomas do app, no Android, como em qualquer app.',
      'other': 'Só neste aparelho.',
    });
    return '$_temp0 Os idiomas da box são configurações da box, não deste aparelho.';
  }

  @override
  String linkProblem(String kind, String detail, String boxApi, String minApp, String thisApp) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'boxSaid': 'A box respondeu $detail',
      'signInAgain': 'Cloudflare Access: faça login de novo ($detail)',
      'accessRequired': 'A box está atrás do Cloudflare Access: faça login',
      'accessRefused': 'O Cloudflare Access recusou o login',
      'unexpected': 'Resposta inesperada: $detail',
      'unreachable': 'Sem conexão: $detail',
      'socketClosed': 'A conexão fechou',
      'noAnswer': 'Sem resposta a tempo: $detail',
      'otherApi': 'A box fala /m/v$boxApi, este app /m/v1',
      'appTooOld': 'A box pede o app $minApp ou mais novo; este é o $thisApp',
      'other': '$detail',
    });
    return '$_temp0';
  }

  @override
  String mergeConflictGoal(String branch, String base) {
    return 'Resolva o conflito de merge de $branch em $base';
  }

  @override
  String mergeConflictGoalFiles(String branch, String base, String files) {
    return 'Resolva o conflito de merge de $branch em $base (conflitos: $files)';
  }

  @override
  String get newSessionShell => 'Shell';

  @override
  String get appearanceSystem => 'Sistema';

  @override
  String get linkOpen => 'Abrir';

  @override
  String get linkOpenInAnotherApp => 'Abrir em outro app';

  @override
  String get linkCopy => 'Copiar';

  @override
  String get linkShare => 'Compartilhar';

  @override
  String get linkOpenInViewer => 'Abrir no visualizador';

  @override
  String get linkCopyPath => 'Copiar caminho';

  @override
  String get linkSharePath => 'Compartilhar caminho';

  @override
  String get linkTellSysop => 'Contar ao sysop sobre isto';

  @override
  String get linkTellSysopHint => 'O que o sysop deve fazer com isto?';

  @override
  String get linkToldSysop => 'Enviado ao sysop';

  @override
  String get linkCopied => 'Copiado';

  @override
  String get linkOpenFailed => 'Não foi possível abrir este link';

  @override
  String get closedTabWake => 'Retomar';

  @override
  String get closedTabHome => 'Voltar ao início';

  @override
  String get closedTabUnknown => 'Uma sessão fechada';

  @override
  String get sysopConfigTitle => 'Autonomia do sysop';

  @override
  String get sysopConfigNote =>
      'Fica guardada na box, para todos os aparelhos; o sysop segue a partir do próximo pedido. Mais autonomia pede Face ID, digital ou a sua confirmação antes.';

  @override
  String sysopConfigRaiseTitle(String level) {
    return 'Mudar o sysop para $level?';
  }

  @override
  String get sysopConfigRaise => 'Mudar';

  @override
  String sysopConfigChange(String from, String to) {
    return 'Autonomia: $from → $to';
  }

  @override
  String homeSubAgents(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count agentes',
      one: '1 agente',
      zero: '0 agentes',
    );
    return '$_temp0';
  }

  @override
  String homeSubBusy(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ativos',
      one: '1 ativo',
      zero: '0 ativos',
    );
    return '$_temp0';
  }

  @override
  String homeSubShells(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count shells', one: '1 shell');
    return '$_temp0';
  }

  @override
  String get homeHeadHint => 'Abre a box';

  @override
  String get hubTitle => 'Box';

  @override
  String get hubOnTheBox => 'NA BOX';

  @override
  String get hubPreviews => 'Previews';

  @override
  String get hubUsage => 'Uso';

  @override
  String hubUsageToday(String amount) {
    return '$amount hoje';
  }

  @override
  String get hubFiles => 'Arquivos';

  @override
  String get previewsTitle => 'Previews';

  @override
  String get previewsShared => 'COMPARTILHADAS';

  @override
  String get previewsDetected => 'DETECTADAS, NÃO COMPARTILHADAS';

  @override
  String get previewsDetectedNote =>
      'Servidores escutando num repositório da box. Compartilhe um pela box para abri-lo aqui.';

  @override
  String previewsState(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'up': 'No ar',
      'listening': 'Escutando',
      'down': 'Fora do ar',
      'other': 'Desconhecido',
    });
    return '$_temp0';
  }

  @override
  String previewsLatency(int ms) {
    return '$ms ms';
  }

  @override
  String get previewsWorktree => 'worktree';

  @override
  String previewsRowLabel(String name, int port, String state) {
    return '$name, porta $port, $state';
  }

  @override
  String get previewsOpen => 'Abrir';

  @override
  String get previewsOpenInAnotherApp => 'Abrir em outro app';

  @override
  String get previewsCopyLink => 'Copiar link';

  @override
  String get previewsCopy => 'Copiar';

  @override
  String get previewsShare => 'Compartilhar';

  @override
  String get previewsCopyCommand => 'Copiar comando';

  @override
  String get previewsCopied => 'Copiado';

  @override
  String get previewsOpenFailed => 'Não foi possível abrir esta preview';

  @override
  String get previewsDownLine => 'Nada responde nesta porta agora. Inicie o servidor dela na box de novo.';

  @override
  String get previewsDetectedLine => 'Ainda não compartilhada: rode isto na box para abri-la aqui e pelo túnel.';

  @override
  String get previewsEmptyTitle => 'Nenhuma preview ainda';

  @override
  String get previewsEmptyLine =>
      'Inicie um servidor na box em 127.0.0.1 e compartilhe com swarmbox-preview <porta>. Ele aparece aqui.';

  @override
  String get previewsEmptyCommand => 'swarmbox-preview <porta>';

  @override
  String get previewsFailed => 'A box não respondeu: a lista tenta de novo em alguns segundos.';

  @override
  String get previewsUnsupported => 'Esta box não mostra as previews dela no app. Atualize a box para vê-las aqui.';

  @override
  String get previewsSettingsRow => 'Previews';

  @override
  String previewsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count no ar',
      one: '1 no ar',
      zero: 'nenhuma no ar',
    );
    return '$_temp0';
  }

  @override
  String get usageTitle => 'Uso';

  @override
  String get usageRange24h => '24 h';

  @override
  String get usageRange7d => '7 d';

  @override
  String get usageRange30d => '30 d';

  @override
  String get usageRangeAll => 'Tudo';

  @override
  String usageRangeLong(String range) {
    String _temp0 = intl.Intl.selectLogic(range, {
      'day': 'Últimas 24 horas',
      'week': 'Últimos 7 dias',
      'month': 'Últimos 30 dias',
      'other': 'Todo o histórico',
    });
    return '$_temp0';
  }

  @override
  String get usageMeasureTokens => 'Tokens';

  @override
  String usageChangeUp(String pct, String range) {
    String _temp0 = intl.Intl.selectLogic(range, {
      'day': 'nas 24 horas anteriores',
      'week': 'nos 7 dias anteriores',
      'other': 'nos 30 dias anteriores',
    });
    return '$pct a mais que $_temp0';
  }

  @override
  String usageChangeDown(String pct, String range) {
    String _temp0 = intl.Intl.selectLogic(range, {
      'day': 'nas 24 horas anteriores',
      'week': 'nos 7 dias anteriores',
      'other': 'nos 30 dias anteriores',
    });
    return '$pct a menos que $_temp0';
  }

  @override
  String usageChangeSame(String range) {
    String _temp0 = intl.Intl.selectLogic(range, {
      'day': 'nas 24 horas anteriores',
      'week': 'nos 7 dias anteriores',
      'other': 'nos 30 dias anteriores',
    });
    return 'O mesmo que $_temp0';
  }

  @override
  String usagePaceMonth(String amount) {
    return '≈ $amount em 30 dias neste ritmo';
  }

  @override
  String usagePaceDay(String amount) {
    return '≈ $amount por dia';
  }

  @override
  String usageShareOfRange(String pct) {
    return '$pct do período';
  }

  @override
  String usageWeekOf(String date) {
    return 'Semana de $date';
  }

  @override
  String usageTokenCount(String count) {
    return '$count tokens';
  }

  @override
  String get usageShowAll => 'Mostrar todos os agentes';

  @override
  String usageChartSummary(String range, String total, String when, String peak) {
    return '$range, $total. O maior: $when, $peak.';
  }

  @override
  String get usageChartHint => 'Toque e arraste pelas barras para ler cada uma.';

  @override
  String get usageBreakdown => 'PARA ONDE FOI';

  @override
  String get usageByAgent => 'Por agente';

  @override
  String get usageByModel => 'Por modelo';

  @override
  String get usageByWorktree => 'Por worktree';

  @override
  String get usageCache => 'Cache';

  @override
  String usageCacheHit(String pct) {
    return '$pct de cache hit';
  }

  @override
  String get usageCacheHitRate => 'Cache hit';

  @override
  String usageSessions(int count) {
    final intl.NumberFormat countNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$countString sessões', one: '1 sessão');
    return '$_temp0';
  }

  @override
  String usageMessages(int count) {
    final intl.NumberFormat countNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString requisições',
      one: '1 requisição',
    );
    return '$_temp0';
  }

  @override
  String get usageNoPrice => 'sem preço de tabela';

  @override
  String get usageByAgentHint => 'Toque num agente para mostrar só ele no gráfico.';

  @override
  String get usageByWorktreeNote => 'Uma sessão conta para a pasta onde começou.';

  @override
  String usageCacheSaved(String amount) {
    return 'Economizou ≈ $amount em relação ao preço do input';
  }

  @override
  String get usageCacheReads => 'Cache read';

  @override
  String get usageCacheWrites => 'Cache write';

  @override
  String get usageCacheInput => 'Input sem cache';

  @override
  String get usageCacheByModel => 'CACHE HIT POR MODELO';

  @override
  String get usageCacheDefinition =>
      'Cache hit = cache read ÷ input. Cai com uma sessão nova, uma pausa longa ou uma mudança no início do prompt.';

  @override
  String usagePricesAsOf(String date) {
    return 'Uma estimativa a preços de tabela de $date, não uma fatura.';
  }

  @override
  String get usageTruncated => 'Algumas linhas ficaram de fora; os totais contam tudo.';

  @override
  String get usageEmptyTitle => 'Nenhum gasto';

  @override
  String get usageEmptyBody => 'Nenhum agente usou um modelo neste período. Tente um mais longo.';

  @override
  String get usageUnsupportedTitle => 'Esta box não informa o uso';

  @override
  String get usageUnsupportedBody => 'Atualize o SwarmBox na box para ver o que os agentes gastam.';

  @override
  String get usageUnavailableTitle => 'Ainda não há uso para ler';

  @override
  String get usageUnavailableBody => 'A box não tem o relatório de uso: atualize a imagem dela.';

  @override
  String get usageFailedTitle => 'Não deu para ler o uso';

  @override
  String get usageFailedBody => 'Puxe para baixo para tentar de novo.';

  @override
  String get usageRetry => 'Tentar de novo';

  @override
  String get viewerShare => 'Compartilhar';

  @override
  String get viewerShowSource => 'Mostrar código-fonte';

  @override
  String get viewerShowFormatted => 'Mostrar formatado';

  @override
  String get viewerWrapLines => 'Quebrar linhas';

  @override
  String get viewerFullPath => 'Caminho completo';

  @override
  String get viewerCopyPath => 'Copiar caminho';

  @override
  String get viewerCopied => 'Copiado';

  @override
  String get viewerCopyCode => 'Copiar código';

  @override
  String get viewerDiagram => 'Diagrama Mermaid';

  @override
  String viewerTruncated(String shown, String size) {
    return 'Mostrando os primeiros $shown de $size';
  }

  @override
  String get viewerLoadMore => 'Carregar mais';

  @override
  String viewerRowsCut(int count) {
    return 'As primeiras $count linhas';
  }

  @override
  String viewerRowTitle(int number) {
    return 'Linha $number';
  }

  @override
  String viewerJsonKeys(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count chaves', one: '1 chave');
    return '$_temp0';
  }

  @override
  String viewerJsonItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count itens', one: '1 item');
    return '$_temp0';
  }

  @override
  String get viewerNotJson => 'Não foi possível ler este JSON: o código-fonte é mostrado';

  @override
  String viewerImageCount(int index, int count) {
    return '$index de $count';
  }

  @override
  String get viewerOpenIn => 'Abrir em…';

  @override
  String get viewerOtherHint => 'Outro app do aparelho abre este arquivo.';

  @override
  String viewerKind(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'pdf': 'Documento PDF',
      'video': 'Vídeo',
      'audio': 'Áudio',
      'html': 'Página web',
      'other': 'Arquivo',
    });
    return '$_temp0';
  }

  @override
  String viewerProblem(String problem) {
    String _temp0 = intl.Intl.selectLogic(problem, {
      'notFound': 'Este arquivo não existe mais',
      'outsideRoot': 'Este arquivo está fora das pastas que a box compartilha',
      'restricted': 'A box nunca mostra este arquivo',
      'tooLarge': 'Este arquivo é grande demais para o celular',
      'folder': 'Isto é uma pasta',
      'notText': 'Este arquivo não é texto',
      'unsupported': 'Esta box ainda não mostra arquivos',
      'unreachable': 'Não foi possível alcançar a box',
      'other': 'Não foi possível ler o arquivo',
    });
    return '$_temp0';
  }

  @override
  String viewerProblemHint(String problem) {
    String _temp0 = intl.Intl.selectLogic(problem, {
      'restricted': 'Chaves, logins e as configurações da própria box ficam na box.',
      'unsupported': 'Atualize a box para abrir arquivos pelo app.',
      'notFound': 'Pode ter sido movido ou apagado.',
      'unreachable': 'Puxe para baixo para tentar de novo.',
      'other': 'Puxe para baixo para tentar de novo.',
    });
    return '$_temp0';
  }

  @override
  String get viewerRetry => 'Tentar de novo';

  @override
  String get viewerShareFailed => 'Não foi possível compartilhar este arquivo';

  @override
  String get viewerImageFailed => 'Não foi possível mostrar esta imagem';

  @override
  String get viewerChecked => 'feito';

  @override
  String get viewerUnchecked => 'a fazer';

  @override
  String viewerAlert(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'note': 'Nota',
      'tip': 'Dica',
      'important': 'Importante',
      'warning': 'Atenção',
      'caution': 'Cuidado',
      'other': 'Nota',
    });
    return '$_temp0';
  }

  @override
  String get viewerLoading => 'Carregando o arquivo';

  @override
  String repoHeadContext(String state, String age) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'ready': 'pronto · $age',
      'writing': 'escrevendo',
      'stuck': 'sem resposta',
      'other': 'falhou',
    });
    return '$_temp0';
  }

  @override
  String repoHeadToPush(int count) {
    return '$count para push';
  }

  @override
  String repoHeadChanged(int count) {
    return '$count sem commit';
  }

  @override
  String repoHeadAgents(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count agentes', one: '1 agente');
    return '$_temp0';
  }

  @override
  String get repoHeadHint => 'Mostra o estado e as ações';

  @override
  String repoFold(String name) {
    return 'Agentes de $name';
  }

  @override
  String repoSpokenContext(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'ready': 'contexto pronto',
      'writing': 'contexto sendo escrito',
      'stuck': 'contexto sem resposta',
      'other': 'contexto falhou',
    });
    return '$_temp0';
  }

  @override
  String get repoSpokenWrittenNow => 'escrito agora mesmo';

  @override
  String repoSpokenWrittenMinutes(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'escrito há $n minutos',
      one: 'escrito há 1 minuto',
    );
    return '$_temp0';
  }

  @override
  String repoSpokenWrittenHours(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'escrito há $n horas',
      one: 'escrito há 1 hora',
    );
    return '$_temp0';
  }

  @override
  String repoSpokenWrittenDays(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: 'escrito há $n dias', one: 'escrito há 1 dia');
    return '$_temp0';
  }

  @override
  String repoSpokenToPush(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count commits para push',
      one: '1 commit para push',
    );
    return '$_temp0';
  }

  @override
  String repoSpokenBehind(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count commits atrás do upstream',
      one: '1 commit atrás do upstream',
    );
    return '$_temp0';
  }

  @override
  String repoSpokenChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count alterações sem commit',
      one: '1 alteração sem commit',
    );
    return '$_temp0';
  }

  @override
  String get repoSheetStatus => 'ESTADO';

  @override
  String repoSheetBehind(int count) {
    return '$count atrás';
  }

  @override
  String get repoSheetUpToDate => 'em dia';

  @override
  String repoSheetTracks(String upstream) {
    return 'segue $upstream';
  }

  @override
  String get repoSheetNoUpstream => 'sem upstream';

  @override
  String get repoSheetContext => 'Contexto do repositório';

  @override
  String get repoSheetNewAgent => 'Novo agente aqui';

  @override
  String get repoSheetBrowse => 'Navegar nos arquivos';

  @override
  String get repoSheetMergeAll => 'Merge de tudo com o sysop';

  @override
  String repoSheetWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count worktrees esperando',
      one: '1 worktree esperando',
    );
    return '$_temp0';
  }

  @override
  String repoMergeAllTitle(String repo) {
    return 'Fazer merge de todas as worktrees de $repo?';
  }

  @override
  String repoMergeAllBody(String branches) {
    return 'O sysop faz o merge de $branches, uma por vez, cada uma na sua base, e pergunta a você quando houver conflito.';
  }

  @override
  String get repoMergeAllConfirm => 'Pedir ao sysop';

  @override
  String repoMergeAllGoal(String repo, String branches) {
    return 'Faça o merge de cada worktree de $repo que espera ($branches) na base, uma por vez. Pare e me pergunte se houver conflito.';
  }

  @override
  String get agentActionRename => 'Renomear';

  @override
  String get agentActionInterrupt => 'Interromper';

  @override
  String get agentActionCopyBranch => 'Copiar branch';

  @override
  String get agentActionClose => 'Fechar';

  @override
  String get agentActionMenu => 'Ações do agente';

  @override
  String get agentSwipePoint => 'Apontar';

  @override
  String get agentSwipeUnpoint => 'Soltar';

  @override
  String agentInterrupted(String name) {
    return 'Interrupção enviada a $name';
  }

  @override
  String agentCloseTitle(String name) {
    return 'Fechar $name?';
  }

  @override
  String get agentCloseWorking => 'Está trabalhando: fechar interrompe o que estiver fazendo.';

  @override
  String get agentCloseParked => 'A sessão fica pausada, para retomar depois com a conversa.';

  @override
  String agentCloseParkedWorktree(String branch) {
    return 'A sessão fica pausada com a worktree $branch e os commits dela, para retomar depois.';
  }

  @override
  String agentClosePending(String branch) {
    return 'A worktree $branch e os commits dela ficam pendentes, para fazer merge ou remover.';
  }

  @override
  String get agentCloseEnds => 'A aba fecha e nada fica para retomar.';

  @override
  String agentClosed(String name) {
    return 'Aba $name fechada';
  }

  @override
  String get agentRenameTitle => 'Renomear a aba';

  @override
  String get agentRenameHint => 'Nome da aba';

  @override
  String get folderHome => 'Início';

  @override
  String folderItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count itens',
      one: '1 item',
      zero: 'vazia',
    );
    return '$_temp0';
  }

  @override
  String get folderSortName => 'Nome';

  @override
  String get folderSortDate => 'Data';

  @override
  String get folderShowHidden => 'Mostrar arquivos ocultos';

  @override
  String get folderEmpty => 'Esta pasta está vazia';

  @override
  String get folderOnlyHidden => 'Só há arquivos ocultos aqui';

  @override
  String get folderActions => 'Ações';

  @override
  String folderTruncated(int count) {
    return 'Mostrando os primeiros $count';
  }

  @override
  String folderOmitted(int count) {
    return 'mais $count não listados';
  }

  @override
  String folderOmittedAtLeast(int count) {
    return 'mais de $count não listados';
  }

  @override
  String folderProblem(String problem) {
    String _temp0 = intl.Intl.selectLogic(problem, {
      'notFound': 'Esta pasta não existe mais',
      'outsideRoot': 'Esta pasta está fora das pastas que a box compartilha',
      'restricted': 'A box nunca mostra esta pasta',
      'unsupported': 'Esta box ainda não mostra arquivos',
      'unreachable': 'Não foi possível alcançar a box',
      'other': 'Não foi possível ler a pasta',
    });
    return '$_temp0';
  }

  @override
  String get folderLoading => 'Carregando a pasta';

  @override
  String get lensFiles => 'Arquivos';

  @override
  String tabRefOpen(String name) {
    return '$name, abrir a aba';
  }

  @override
  String tabRefClosed(String name) {
    return '$name, fechada';
  }

  @override
  String tabRefGone(String name) {
    return '$name, uma aba que não está mais aberta';
  }

  @override
  String get terminalKeyCtrlD => 'Ctrl+D';

  @override
  String get terminalKeyCtrlZ => 'Ctrl+Z';

  @override
  String get terminalKeyCtrlL => 'Ctrl+L';

  @override
  String get terminalKeyCtrlR => 'Ctrl+R';

  @override
  String get terminalKeyCtrlA => 'Ctrl+A';

  @override
  String get terminalKeyCtrlE => 'Ctrl+E';

  @override
  String get terminalKeyShiftTab => 'Shift+Tab';

  @override
  String get terminalKeyHome => 'Home';

  @override
  String get terminalKeyEnd => 'End';

  @override
  String get terminalKeyPgUp => 'Page Up';

  @override
  String get terminalKeyPgDn => 'Page Down';

  @override
  String get terminalKeyPipe => 'Barra vertical';

  @override
  String get terminalKeyTilde => 'Til';

  @override
  String get terminalKeySlash => 'Barra';

  @override
  String get terminalKeyHyphen => 'Hífen';

  @override
  String get terminalKeyUnderscore => 'Sublinhado';

  @override
  String get terminalKeyBacktick => 'Crase';

  @override
  String terminalKeyPage(int page, int total) {
    return 'Página de teclas $page de $total';
  }

  @override
  String get terminalPaste => 'Colar';

  @override
  String get terminalCopyScreen => 'Copiar tela';

  @override
  String get terminalScreenCopied => 'Tela copiada';

  @override
  String get terminalClipboardEmpty => 'Área de transferência vazia';

  @override
  String terminalPasteTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Colar $count linhas?',
      one: 'Colar 1 linha?',
    );
    return '$_temp0';
  }

  @override
  String get terminalPasteNote => 'Cada linha é enviada como se você apertasse Enter neste terminal.';

  @override
  String get terminalPasteConfirm => 'Colar';

  @override
  String terminalFontSize(int size) {
    return '$size pt';
  }

  @override
  String terminalFontSizeReset(int size) {
    return 'Padrão · $size pt';
  }

  @override
  String get terminalCwdTitle => 'Pasta atual';

  @override
  String get terminalCwdCopy => 'Copiar caminho';

  @override
  String get terminalCwdCopied => 'Caminho copiado';

  @override
  String get terminalCwdBrowse => 'Navegar nos arquivos';

  @override
  String get feedbackSection => 'TOQUE';

  @override
  String get feedbackHaptics => 'Vibração ao tocar';

  @override
  String get feedbackHapticsLine =>
      'Sentida ao segurar para permitir, negar, falar, puxar para atualizar e quando chega uma aprovação.';

  @override
  String get feedbackHapticsNone => 'Este dispositivo não vibra.';

  @override
  String get homeStateLoading => 'Carregando a sua box';

  @override
  String get homeStateEmptyTitle => 'Nenhuma sessão ainda';

  @override
  String get homeStateEmptyBody =>
      'Inicie um agente em um dos seus repositórios, ou diga ao sysop o que você quer feito.';

  @override
  String get homeStateAskSysop => 'Pedir ao sysop';

  @override
  String homeStateOfflineSince(DateTime time) {
    final intl.DateFormat timeDateFormat = intl.DateFormat.Hm(localeName);
    final String timeString = timeDateFormat.format(time);

    return 'Fora do ar desde $timeString · mostrando o que a box disse por último';
  }

  @override
  String get homeStateOffline => 'Fora do ar · mostrando o que a box disse por último';

  @override
  String get homeStateStuck => 'Ainda tentando. Veja se a box está rodando (swarmbox no host) ou o seu túnel.';

  @override
  String get homeStateRetry => 'Tentar agora';

  @override
  String get homeStateBack => 'Conexão restabelecida';

  @override
  String get notifSection => 'NOTIFICAÇÕES';

  @override
  String get notifEnable => 'Permitir notificações';

  @override
  String get notifEnableValue => 'Desativadas';

  @override
  String get notifBlockedValue => 'Desativadas no sistema';

  @override
  String get notifApprovals => 'Aprovações';

  @override
  String get notifQuestions => 'Perguntas';

  @override
  String get notifBlockedAgents => 'Agentes bloqueados';

  @override
  String get notifFinishedGoals => 'Objetivos concluídos';

  @override
  String get notifSysopNotices => 'Avisos do Sysop';

  @override
  String get notifFootGranted =>
      'Enviadas enquanto houver conexão. O selo no ícone do app acompanha a Caixa de entrada.';

  @override
  String get notifFootAsk =>
      'Permita as notificações para saber quando um agente travar, um objetivo terminar ou o Sysop perguntar. Até lá, nenhuma destas é enviada.';

  @override
  String get notifFootDeniedSystem =>
      'As notificações do SwarmBox estão desativadas nas configurações do sistema, então nenhuma destas é enviada.';

  @override
  String get notifFootDeniedWeb =>
      'As notificações estão bloqueadas neste navegador, então nenhuma destas é enviada. Permita na barra de endereço.';

  @override
  String get notifFootUnsupported => 'Este navegador não oferece suporte a notificações.';

  @override
  String get notifApprovalTitle => 'Aprovação pendente';

  @override
  String notifApprovalForAgent(String agent) {
    return 'Aprovação pendente · $agent';
  }

  @override
  String get notifQuestionTitle => 'O Sysop perguntou';

  @override
  String notifBlockedTitle(String agent) {
    return '$agent precisa de você';
  }

  @override
  String get notifBlockedFallback => 'Aguardando permissão';

  @override
  String get notifGoalFinishedTitle => 'Objetivo concluído';

  @override
  String get notifGoalFailedTitle => 'Objetivo falhou';

  @override
  String notifSysopNoticeTitle(String box) {
    return '$box · Sysop';
  }

  @override
  String a11yAgentBlocked(String name) {
    return '$name precisa de você';
  }

  @override
  String a11yAgentFinished(String name) {
    return '$name terminou';
  }

  @override
  String a11yApprovalArrived(String summary) {
    return 'Aprovação necessária: $summary';
  }

  @override
  String a11yNewAgentInRepo(String repo) {
    return 'Novo agente em $repo';
  }

  @override
  String a11yWakeSession(String name) {
    return 'Acordar $name';
  }

  @override
  String get a11yOpenSysopHint => 'Abre a conversa com o sysop';

  @override
  String cardAxis(String axis) {
    String _temp0 = intl.Intl.selectLogic(axis, {
      'starting': 'iniciando',
      'working': 'trabalhando',
      'blocked': 'bloqueado',
      'error': 'erro',
      'stuck': 'travado?',
      'done': 'concluído',
      'idle': 'ocioso',
      'other': 'desconhecido',
    });
    return '$_temp0';
  }

  @override
  String cardWorkingProgress(int progress) {
    return 'trabalhando $progress%';
  }

  @override
  String cardBackground(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n em segundo plano',
      one: '1 em segundo plano',
    );
    return '$_temp0';
  }

  @override
  String cardWork(String kind, int n, String base) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'changed': '$n sem commit',
      'unmerged': '$n para merge',
      'conflict': 'conflito',
      'merged': 'em $base',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String cardNext(String step) {
    String _temp0 = intl.Intl.selectLogic(step, {
      'answer': 'Responda',
      'readError': 'Leia o erro',
      'readAnswer': 'Leia a resposta',
      'resolve': 'Resolva os conflitos',
      'other': 'Abrir',
    });
    return '$_temp0';
  }

  @override
  String get cardNextHint => 'Próximo passo';

  @override
  String get cardStuckTitle => 'Talvez travado';

  @override
  String cardStuckBody(int minutes) {
    return 'Está trabalhando, mas não diz nada nem mostra atividade há $minutes min. Nada é feito automaticamente: escolha abaixo o que fazer.';
  }

  @override
  String get previewsDetectedNoteManage =>
      'Servidores escutando num repositório da box. Deslize para a direita ou toque em um para compartilhar.';

  @override
  String get previewsShareServer => 'Compartilhar como preview';

  @override
  String get previewsStopSharing => 'Parar de compartilhar';

  @override
  String previewsStopConfirmTitle(String name) {
    return 'Parar de compartilhar $name?';
  }

  @override
  String previewsStopConfirmBody(int port) {
    return ':$port deixa de ser acessível no endereço público. O servidor continua rodando.';
  }

  @override
  String previewsSharedDone(int port) {
    return 'A porta $port agora está compartilhada.';
  }

  @override
  String previewsStoppedDone(int port) {
    return 'Compartilhamento parado em :$port';
  }

  @override
  String get previewsUndo => 'Desfazer';

  @override
  String previewsRemoveDownButton(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Remover $count previews fora do ar',
      one: 'Remover 1 preview fora do ar',
    );
    return '$_temp0';
  }

  @override
  String previewsPruneConfirmTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Remover $count previews fora do ar?',
      one: 'Remover 1 preview fora do ar?',
    );
    return '$_temp0';
  }

  @override
  String previewsPruneConfirmBody(String list) {
    return 'Parar de compartilhar portas em que nada escuta mais:\n\n$list';
  }

  @override
  String get previewsPruneConfirmAction => 'Remover';

  @override
  String previewsPrunedDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count previews fora do ar removidas',
      one: '1 preview fora do ar removida',
    );
    return '$_temp0';
  }

  @override
  String get previewsUnableNoCapability => 'Atualize a box para gerenciar previews aqui';

  @override
  String get previewsUnableNotLive => 'Aguardando a conexão com a box';

  @override
  String previewsShareFailed(int port) {
    return 'Não foi possível compartilhar :$port';
  }

  @override
  String previewsStopFailed(int port) {
    return 'Não foi possível parar de compartilhar :$port';
  }

  @override
  String get previewsPruneFailed => 'Não foi possível remover as previews fora do ar';

  @override
  String get parkAction => 'Pausar';

  @override
  String get parkActionLine => 'Fecha o terminal e guarda a conversa para retomar depois.';

  @override
  String parkConfirmTitle(String title) {
    return 'Pausar $title?';
  }

  @override
  String get parkConfirmBody =>
      'Está trabalhando: pausar interrompe o que estiver fazendo. A conversa fica guardada, para retomar depois.';

  @override
  String parkDone(String title) {
    return '$title pausada';
  }

  @override
  String get parkUndo => 'Desfazer';

  @override
  String get parkWake => 'Retomar';

  @override
  String get parkRename => 'Renomear';

  @override
  String get parkRenameTitle => 'Renomear a sessão pausada';

  @override
  String get parkForget => 'Esquecer';

  @override
  String parkForgetTitle(String title) {
    return 'Esquecer $title?';
  }

  @override
  String get parkForgetBody => 'A conversa não poderá ser retomada.';

  @override
  String parkForgot(String title) {
    return '$title esquecida';
  }

  @override
  String get parkUnsupported => 'Esta box não altera sessões pausadas.';

  @override
  String get onboardingTryDemo => 'Experimentar a box de demonstração';

  @override
  String get onboardingDemoCapsule => 'Demonstração · Conecte sua box';

  @override
  String get onboardingDemoCapsuleHint => 'Abre Conectar, para parear este telefone com a sua box';

  @override
  String get onboardingSkip => 'Pular';

  @override
  String get onboardingContinue => 'Continuar';

  @override
  String get onboardingStart => 'Começar';

  @override
  String onboardingPage(int page, int count) {
    return 'Página $page de $count';
  }

  @override
  String get onboardingHomeTitle => 'O sysop é o seu ponto de partida';

  @override
  String get onboardingHomeBody =>
      'Um agente cuida da box por você. Diga o que quer: ele inicia os agentes, acompanha cada um e conta o que mudou.';

  @override
  String get onboardingApprovalsTitle => 'Aprovações na sua mão';

  @override
  String get onboardingApprovalsBody =>
      'Quando um agente quer rodar algo arriscado, ele espera por você. Segure para permitir; um toque nunca permite.';

  @override
  String get onboardingSpeakTitle => 'Fale com a sua box';

  @override
  String get onboardingSpeakBody => 'Segure Falar e diga o que quer. O sysop ouve e começa a trabalhar.';

  @override
  String get onboardingTipHoldToPoint => 'Segure um agente para apontar o sysop para ele';

  @override
  String get onboardingTipHoldToAllow => 'Pressione e segure para permitir';

  @override
  String get onboardingTipDismiss => 'Dispensar dica';

  @override
  String get onboardingHelpSection => 'Ajuda';

  @override
  String get onboardingShowWelcome => 'Ver as boas-vindas de novo';

  @override
  String get onboardingResetTips => 'Mostrar as dicas de novo';

  @override
  String get onboardingTipsReset => 'As dicas vão aparecer de novo, uma vez cada';

  @override
  String get onboardingLeaveDemo => 'Sair da demonstração';

  @override
  String get onboardingHelpLine => 'Cada dica aparece uma vez, onde ajuda.';

  @override
  String onboardingCounter(int count, int max) {
    return '$count de $max caracteres';
  }

  @override
  String get twoPaneEmptyTitle => 'Nada aberto';

  @override
  String get twoPaneEmptyBody => 'Toque num agente, no sysop ou na box à esquerda para abrir aqui.';

  @override
  String get boxSettingsHead => 'CONFIGURAÇÕES DA BOX';

  @override
  String get boxSettingsAgentLanguage => 'Idioma dos agentes';

  @override
  String get boxSettingsUiLanguage => 'Idioma da interface';

  @override
  String get boxSettingsDefaultAgent => 'Agente padrão';

  @override
  String get boxSettingsNewSessions => 'Novas sessões em';

  @override
  String get boxSettingsAgentAuto => 'Igual ao da interface';

  @override
  String get boxSettingsUiAuto => 'O de cada aparelho';

  @override
  String get boxSettingsAsk => 'Perguntar sempre';

  @override
  String get boxSettingsWorktree => 'Uma worktree nova';

  @override
  String get boxSettingsSameFolder => 'A mesma pasta';

  @override
  String get boxSettingsAskDetail => 'Você escolhe ao abrir';

  @override
  String get boxSettingsWorktreeDetail => 'Branch e pasta próprias; a main fica limpa';

  @override
  String get boxSettingsSameFolderDetail => 'Trabalha na pasta do repositório';

  @override
  String get boxSettingsAgentLanguageFoot =>
      'O idioma em que a SwarmBox escreve para os agentes: os prompts dela e as falas do sysop. Código, commits e docs seguem o idioma do projeto.';

  @override
  String get boxSettingsUiLanguageFoot =>
      'As palavras do Web Studio em todo computador que o abrir. Este app mantém o próprio idioma.';

  @override
  String get boxSettingsDefaultAgentFoot => 'O agente com que uma sessão nova começa: aqui, no Studio e para o sysop.';

  @override
  String get boxSettingsNewSessionsFoot => 'Onde trabalha um agente aberto num repositório.';

  @override
  String get boxSettingsNoAgents => 'Nenhum agente instalado';

  @override
  String get boxSettingsFoot => 'As mudanças valem para a box toda, em todos os aparelhos.';

  @override
  String get boxSettingsLoadFailed => 'Não deu para ler as configurações da box';

  @override
  String get boxSettingsTryAgain => 'Tentar de novo';

  @override
  String get boxSettingsFactsHead => 'SOBRE ESTA BOX';

  @override
  String get boxSettingsVersion => 'Versão';

  @override
  String get boxSettingsImage => 'Imagem';

  @override
  String get boxSettingsCommit => 'Commit';

  @override
  String get boxSettingsVoiceModel => 'Modelo de voz';

  @override
  String get boxSettingsPackages => 'Pacotes';

  @override
  String get boxSettingsLocalModels => 'Modelos locais';

  @override
  String get boxSettingsAddons => 'Addons';

  @override
  String get boxSettingsFactsFoot => 'Toque e segure a versão, a imagem ou o commit para copiar.';

  @override
  String get boxSettingsCopied => 'Copiado';

  @override
  String get boxSettingsMoreInStudio => 'Mais no Web Studio';

  @override
  String get boxSettingsMoreFoot => 'Jobs, stacks, pacotes, addons e modelos locais abrem no Studio, dentro do app.';

  @override
  String get boxSettingsOpenFailed => 'Não deu para abrir o Web Studio';

  @override
  String get shortcutsRow => 'Atalhos de teclado';

  @override
  String get shortcutsTitle => 'Atalhos de teclado';

  @override
  String get shortcutsSearch => 'Buscar';

  @override
  String get shortcutsNewSession => 'Nova sessão';

  @override
  String get shortcutsAgent => 'Abrir o agente 1 a 9';

  @override
  String get shortcutsSettings => 'Configurações';

  @override
  String get shortcutsBack => 'Voltar, ou fechar a folha';

  @override
  String get shortcutsMove => 'Andar pela lista';

  @override
  String get shortcutsOpen => 'Abrir o selecionado';

  @override
  String get shortcutsHelp => 'Mostrar estes atalhos';

  @override
  String get shortcutsCtrl => 'Ctrl';

  @override
  String get shortcutsMeta => 'Meta';

  @override
  String shortcutsTerminalNote(String command) {
    return 'No terminal, toda tecla vai para o programa, inclusive Esc e Ctrl. Os atalhos com $command continuam valendo lá.';
  }

  @override
  String wtAhead(int count) {
    return '$count à frente';
  }

  @override
  String wtBehind(int count) {
    return '$count atrás';
  }

  @override
  String wtChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count alterados', one: '1 alterado');
    return '$_temp0';
  }

  @override
  String get wtConflictChip => 'conflito';

  @override
  String wtLandedChip(String base) {
    return 'já em $base';
  }

  @override
  String wtDetached(String head) {
    return 'desanexada em $head';
  }

  @override
  String get wtCommits => 'Commits';

  @override
  String wtCommitsMore(int shown, int total) {
    return '$shown de $total commits mostrados';
  }

  @override
  String get wtNoCommits => 'Ainda sem commits próprios';

  @override
  String wtCommitSpoken(String subject, String sha, String author, String when) {
    return '$subject, commit $sha de $author, $when';
  }

  @override
  String wtFilesHead(int added, int deleted) {
    return 'Arquivos alterados · +$added −$deleted';
  }

  @override
  String wtFilesMore(int shown, int total) {
    return '$shown de $total arquivos mostrados';
  }

  @override
  String wtNoFiles(String base) {
    return 'Nenhuma mudança em relação a $base';
  }

  @override
  String wtUncommittedNote(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count arquivos ainda sem commit: o merge traz só os commits.',
      one: '1 arquivo ainda sem commit: o merge traz só os commits.',
    );
    return '$_temp0';
  }

  @override
  String wtFileSpoken(String path, String change, int added, int deleted) {
    String _temp0 = intl.Intl.selectLogic(change, {
      'added': 'adicionado',
      'modified': 'modificado',
      'deleted': 'apagado',
      'renamed': 'renomeado',
      'copied': 'copiado',
      'typeChanged': 'tipo alterado',
      'other': 'alterado',
    });
    return '$path, $_temp0, $added linhas adicionadas, $deleted removidas';
  }

  @override
  String get wtMain => 'Checkout principal';

  @override
  String wtMainToPush(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count commits para enviar',
      one: '1 commit para enviar',
      zero: 'Em dia',
    );
    return '$_temp0';
  }

  @override
  String get wtMainNoUpstream => 'Ainda sem upstream para o push';

  @override
  String wtMainDirty(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count arquivos sem commit',
      one: '1 arquivo sem commit',
    );
    return '$_temp0';
  }

  @override
  String get wtPush => 'Push';

  @override
  String get wtPushing => 'Fazendo push…';

  @override
  String get wtPushed => 'Push feito';

  @override
  String get wtPushFailed => 'O push falhou';

  @override
  String wtPushTitle(String branch, String upstream) {
    return 'Push de $branch para $upstream';
  }

  @override
  String wtPushStepHook(String hook) {
    return 'Rodar o hook $hook';
  }

  @override
  String wtPushStepSend(String upstream) {
    return 'Enviar para $upstream';
  }

  @override
  String wtPushStepDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Push de $count commits feito',
      one: 'Push de 1 commit feito',
      zero: 'Push feito',
    );
    return '$_temp0';
  }

  @override
  String wtPushElapsed(int seconds) {
    return '$seconds s';
  }

  @override
  String get wtPushOutput => 'Saída';

  @override
  String get wtPushBackground => 'Continua se você fechar isto; você fica sabendo como terminou.';

  @override
  String get wtPushHide => 'Ocultar';

  @override
  String get wtPushDone => 'Concluído';

  @override
  String wtPushNoticePushed(String branch) {
    return 'Push de $branch feito';
  }

  @override
  String wtPushNoticePushedBody(int count, String upstream) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count commits enviados para $upstream',
      one: '1 commit enviado para $upstream',
      zero: '$upstream está em dia',
    );
    return '$_temp0';
  }

  @override
  String wtPushNoticeFailed(String branch) {
    return 'O push de $branch falhou';
  }

  @override
  String get wtPushNoticeFailedBody => 'Abra a worktree para ver a saída';

  @override
  String wtMergeInto(String base) {
    return 'Fazer merge em $base';
  }

  @override
  String get wtResolveSysop => 'Resolver com o Sysop';

  @override
  String wtNoMergeWhy(String reason, String base) {
    String _temp0 = intl.Intl.selectLogic(reason, {
      'nothingToMerge': 'Nada para fazer merge ainda: sem commits próprios.',
      'landed': 'As mudanças já estão em $base.',
      'mainDirty': '$base tem mudanças sem commit: faça o commit antes.',
      'baseMissing': '$base não existe mais.',
      'detachedHead': 'O HEAD está desanexado: não há branch para o merge.',
      'baseElsewhere': '$base está em checkout em outra worktree.',
      'other': 'A box não vai fazer o merge agora.',
    });
    return '$_temp0';
  }

  @override
  String wtConflictTitle(String base) {
    return 'Um merge em $base teria conflitos';
  }

  @override
  String get wtConflictBody => 'Nada foi alterado. O Sysop pode resolver isso na worktree.';

  @override
  String wtMergeSheetTitle(String branch, String base) {
    return 'Merge de $branch em $base';
  }

  @override
  String wtMergeSummary(int commits, int files) {
    String _temp0 = intl.Intl.pluralLogic(commits, locale: localeName, other: '$commits commits', one: '1 commit');
    String _temp1 = intl.Intl.pluralLogic(files, locale: localeName, other: '$files arquivos', one: '1 arquivo');
    return '$_temp0 · $_temp1';
  }

  @override
  String get wtSquash => 'Squash';

  @override
  String wtSquashHint(String base) {
    return 'Como um único commit em $base';
  }

  @override
  String get wtCloseRemove => 'Fechar e remover';

  @override
  String get wtCloseRemoveHint => 'Apagar a worktree e a branch depois do merge';

  @override
  String get wtCloseRemoveDirty => 'Desligado: os arquivos sem commit se perderiam';

  @override
  String get wtMergeButton => 'Fazer merge';

  @override
  String wtMergeConfirmTitle(String branch) {
    return 'Fazer merge e remover $branch?';
  }

  @override
  String wtMergeConfirmBody(String base, String branch) {
    return 'Os commits vão para $base; depois a worktree e a branch $branch são apagadas.';
  }

  @override
  String get wtMergeConfirmOk => 'Fazer merge e remover';

  @override
  String wtMergedRemoved(String branch, String base) {
    return 'Merge de $branch em $base feito; worktree removida';
  }

  @override
  String get wtMore => 'Mais';

  @override
  String wtSync(String base) {
    return 'Sincronizar com $base';
  }

  @override
  String wtSyncTitle(int count, String base) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Trazer $count commits novos de $base',
      one: 'Trazer 1 commit novo de $base',
      zero: '$base não tem nada novo',
    );
    return '$_temp0';
  }

  @override
  String wtSyncMerge(String base) {
    return 'Fazer merge de $base';
  }

  @override
  String wtSyncRebase(String base) {
    return 'Fazer rebase sobre $base';
  }

  @override
  String wtSynced(String base) {
    return 'Sincronizada com $base';
  }

  @override
  String get wtSyncConflictTitle => 'Sincronização parada: conflitos';

  @override
  String wtSyncConflictBody(String base) {
    return 'Trazer $base geraria conflitos; nada foi alterado.';
  }

  @override
  String wtSyncConflictGoal(String base, String branch, String files) {
    return 'Traga $base para a worktree $branch e resolva os conflitos ($files)';
  }

  @override
  String wtPushMain(String branch) {
    return 'Push de $branch';
  }

  @override
  String get wtRemove => 'Remover worktree';

  @override
  String wtRemoveTitle(String branch) {
    return 'Remover $branch?';
  }

  @override
  String wtRemoveLoses(String what) {
    return 'Perde-se de vez: $what. A pasta e a branch são apagadas.';
  }

  @override
  String wtRemoveLosesCommits(int count, String base) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count commits fora de $base',
      one: '1 commit fora de $base',
    );
    return '$_temp0';
  }

  @override
  String wtRemoveLosesFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count arquivos sem commit',
      one: '1 arquivo sem commit',
    );
    return '$_temp0';
  }

  @override
  String wtRemoveAnd(String first, String second) {
    return '$first e $second';
  }

  @override
  String wtRemoveSafe(String base) {
    return 'Nada se perde: o trabalho está em $base. A pasta e a branch são apagadas.';
  }

  @override
  String get wtRemoveOk => 'Remover';

  @override
  String wtRemoveStepUp(String branch) {
    return 'Remover $branch e perder o trabalho';
  }

  @override
  String wtRemoved(String branch) {
    return '$branch removida';
  }

  @override
  String get wtCommitCopy => 'Copiar SHA';

  @override
  String get wtCommitCopied => 'SHA copiado';

  @override
  String get wtCommitNote => 'A box mostra as mudanças da branch como um todo: veja Arquivos alterados.';

  @override
  String wtDiffOf(int index, int count) {
    return '$index de $count';
  }

  @override
  String get wtDiffBinary => 'Arquivo binário: não há linhas para mostrar.';

  @override
  String get wtDiffEmpty => 'Nenhuma linha mudou (só o modo ou o nome).';

  @override
  String get wtDiffTruncated => 'A box mandou só o começo deste diff.';

  @override
  String get wtDiffFailed => 'Não foi possível ler este diff';

  @override
  String get wtRetry => 'Tentar de novo';

  @override
  String get wtGone => 'Esta worktree não existe mais';

  @override
  String get wtGoneBody => 'Ela foi mesclada ou removida.';

  @override
  String get wtLoadFailed => 'Não foi possível ler esta worktree';

  @override
  String get wtUnsupported => 'Esta box ainda não mostra worktrees por completo: atualize-a.';

  @override
  String wtFailed(String code) {
    String _temp0 = intl.Intl.selectLogic(code, {
      'dirty_worktree': 'Ela tem arquivos sem commit',
      'unmerged_commits': 'Ela tem commits sem merge',
      'push_running': 'Já há um push em andamento',
      'dirty_base': 'O checkout principal tem mudanças sem commit',
      'no_remote': 'O repositório não tem upstream para o push',
      'detached_head': 'O checkout está com o HEAD desanexado',
      'no_such_worktree': 'Esta worktree não existe mais',
      'unreachable': 'Não foi possível alcançar a box: nada foi enviado',
      'unsupported': 'Esta box ainda não faz isso: atualize-a',
      'read_only': 'Esta visão da box só lê',
      'other': 'A box recusou',
    });
    return '$_temp0';
  }

  @override
  String wtFailedSaid(String words, String message) {
    return '$words: $message';
  }

  @override
  String get wtOpenHint => 'Abre a worktree';

  @override
  String get appearanceMode => 'Modo';

  @override
  String get appearanceLight => 'Claro';

  @override
  String get appearanceDark => 'Escuro';

  @override
  String get appearanceTheme => 'Tema';

  @override
  String get appearanceThemeBox => 'Igual à box';

  @override
  String appearanceThemeBoxNow(String family) {
    return '$family no Studio agora';
  }

  @override
  String appearanceThemeBoxSilent(String family) {
    return '$family: esta box não informa seu tema';
  }

  @override
  String get appearanceThemeFamiliesHead => 'ESTE APARELHO';

  @override
  String get appearanceThemeFoot =>
      'Todo tema tem uma variante clara e uma escura: o Modo diz qual aparece. Um tema escolhido aqui fica só neste aparelho; a box e o Studio mantêm o deles.';

  @override
  String get appearanceModeLine =>
      'Sistema segue o modo claro ou escuro deste aparelho, no tema que você escolher abaixo.';

  @override
  String get notFoundLine => 'Esta página não existe no app';

  @override
  String get notFoundHint => 'O link pode ser de uma versão antiga do app, ou ter sido digitado errado.';

  @override
  String get notFoundHome => 'Voltar ao início';

  @override
  String get notFoundAsk => 'Perguntar ao sysop';

  @override
  String notFoundAskDraft(String path) {
    return 'Abri um link que o app não conhece: $path. Para que era?';
  }

  @override
  String get notFoundDetails => 'Detalhes';

  @override
  String closedTabParkedAt(String time) {
    return 'Fechada às $time e pausada: retome para continuar de onde parou.';
  }

  @override
  String closedTabGoneAt(String time) {
    return 'Fechada às $time: a aba não existe mais na box.';
  }

  @override
  String get closedTabParkedEarlier => 'Fechada e pausada: retome para continuar de onde parou.';

  @override
  String get closedTabGoneEarlier => 'Foi fechada na box antes que este app a visse.';

  @override
  String get closedTabState => 'fechada';

  @override
  String get closedTabLastSummary => 'ÚLTIMO RESUMO';

  @override
  String get viewerMissingOpenFolder => 'Abrir a pasta';

  @override
  String get viewerMissingAsk => 'Perguntar ao sysop onde foi parar';

  @override
  String viewerMissingAskDraft(String path) {
    return 'Onde foi parar $path?';
  }

  @override
  String get connectionReconnect => 'Reconectar agora';

  @override
  String get connectionPairAgain => 'Parear de novo';

  @override
  String connectionPairAgainTitle(String box) {
    return 'Parear de novo com $box?';
  }

  @override
  String connectionPairAgainBody(String box) {
    return 'Este telefone ganha um novo pareamento com $box, no mesmo endereço. O antigo continua na lista da box até ser removido lá.';
  }

  @override
  String connectionPairAgainDone(String box) {
    return 'Pareado de novo com $box';
  }

  @override
  String get connectionPairAgainFailed => 'Não deu para parear de novo: o pareamento antigo continua.';

  @override
  String connectionForgetStepUp(String box) {
    return 'Esquecer $box neste telefone';
  }

  @override
  String get connectionDetails => 'Detalhes técnicos';

  @override
  String get connectionDetailsCopied => 'Detalhes técnicos copiados';

  @override
  String get connectionDetailsFoot => 'Toque e segure para copiá-los num relato de problema.';

  @override
  String get connectionDemoConnect => 'Conectar sua própria box';

  @override
  String get adminHead => 'ADMINISTRAÇÃO';

  @override
  String get adminStacks => 'Stacks';

  @override
  String get adminPackages => 'Pacotes';

  @override
  String get adminAddons => 'Addons';

  @override
  String get adminModels => 'Modelos locais';

  @override
  String get adminRestart => 'Reiniciar a box';

  @override
  String adminStacksWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count para confiar',
      one: '1 para confiar',
    );
    return '$_temp0';
  }

  @override
  String adminProjectsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count projetos',
      one: '1 projeto',
      zero: 'Nenhum projeto',
    );
    return '$_temp0';
  }

  @override
  String adminPackagesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count instalados',
      one: '1 instalado',
      zero: 'Nenhum',
    );
    return '$_temp0';
  }

  @override
  String adminAddonsOn(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count ligados', one: '1 ligado');
    return '$_temp0';
  }

  @override
  String adminModelLoadedValue(String model) {
    return '$model carregado';
  }

  @override
  String get adminNoModelLoaded => 'Nenhum carregado';

  @override
  String get adminFoot => 'As mudanças aqui valem para a box toda, e cada uma pede para você confirmar que é você.';

  @override
  String get adminNotAllowedRow => 'Administração';

  @override
  String get adminNotAllowedValue => 'Não permitida';

  @override
  String get adminNotAllowedFoot =>
      'Este celular foi pareado sem administração. Para cuidar de stacks, pacotes, addons e modelos daqui, pareie de novo e permita Administração na tela de pareamento da box.';

  @override
  String adminJobTitle(String kind, String target) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'stackTrust': 'Confiar e fazer build de $target',
      'stackBuild': 'Build de $target',
      'stackGc': 'Liberar espaço',
      'packageAdd': 'Adicionar $target',
      'packageRemove': 'Remover $target',
      'addonEnable': 'Ligar $target',
      'addonDisable': 'Desligar $target',
      'modelLoad': 'Carregar $target',
      'modelUnload': 'Descarregar $target',
      'modelDefault': 'Tornar $target o padrão',
      'modelRemove': 'Remover $target',
      'modelAdd': 'Baixar $target',
      'restart': 'Reiniciar a box',
      'other': 'Um job na box',
    });
    return '$_temp0';
  }

  @override
  String adminJobState(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'running': 'Em andamento',
      'ok': 'Concluído',
      'failed': 'Falhou',
      'cancelled': 'Cancelado',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String get adminJobPhases => 'ETAPAS';

  @override
  String get adminJobLog => 'LOG';

  @override
  String get adminJobBackground => 'Ocultar';

  @override
  String get adminJobClose => 'Fechar';

  @override
  String get adminJobBackgroundNote => 'Pode fechar: o job continua na box, e a tela Box mostra o andamento.';

  @override
  String get adminJobCancel => 'Cancelar job';

  @override
  String get adminJobCancelTitle => 'Cancelar este job?';

  @override
  String get adminJobCancelBody => 'A box para o job onde ele estiver; o que já terminou fica.';

  @override
  String get adminJobKeepRunning => 'Deixar rodando';

  @override
  String adminJobDoneSnack(String title) {
    return '$title: feito';
  }

  @override
  String get adminNotifJobDone => 'Job da box concluído';

  @override
  String get adminNotifJobFailed => 'Job da box falhou';

  @override
  String get adminStepUpReason => 'Confirme que é você para mudar a box';

  @override
  String get adminLoadFailed => 'Não deu para ler isto da box';

  @override
  String get adminTryAgain => 'Tentar de novo';

  @override
  String get adminStoreFree => 'Livre no disco';

  @override
  String get adminStoreReclaimable => 'Sem uso por nenhuma stack';

  @override
  String get adminFreeSpace => 'Liberar espaço';

  @override
  String adminFreeSpaceTitle(String size) {
    return 'Liberar $size?';
  }

  @override
  String get adminFreeSpaceBody =>
      'Apaga do store do Nix o que nenhuma stack usa. Um projeto que precisar de novo baixa de novo.';

  @override
  String get adminFreeSpaceNothing => 'Nada para liberar';

  @override
  String get adminProjectsHead => 'PROJETOS';

  @override
  String adminProjectState(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'waiting': 'Aguarda confiança',
      'ready': 'Pronta',
      'notBuilt': 'Sem build',
      'building': 'Fazendo build',
      'orphan': 'Pasta sumiu',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String get adminProjectsFoot =>
      'Deslize um projeto para fazer o build de novo. Um projeto em que você ainda não confiou pede no Inbox.';

  @override
  String get adminBuildAgain => 'Build de novo';

  @override
  String get adminStacksUnavailable => 'Esta box não tem stacks.';

  @override
  String get adminAgentHere => 'um agente trabalha aqui';

  @override
  String adminTrustTitle(String path) {
    return '$path quer carregar o devenv dele';
  }

  @override
  String get adminTrustBody => 'Carregar roda o código do projeto na box.';

  @override
  String get adminTrustAction => 'Confiar e fazer build';

  @override
  String adminTrustConfirmTitle(String path) {
    return 'Confiar em $path?';
  }

  @override
  String get adminTrustConfirmBody =>
      'O devenv dele roda como você na box, com seus arquivos e chaves. Confie só num projeto que você conhece.';

  @override
  String get adminPackagesSearch => 'Buscar no nixpkgs';

  @override
  String get adminPackagesInstalledHead => 'INSTALADOS NA BOX';

  @override
  String get adminResultsHead => 'RESULTADOS';

  @override
  String adminNoResults(String query) {
    return 'Nada para “$query”';
  }

  @override
  String get adminPackagesNone => 'Nenhum pacote instalado ainda. Busque para adicionar.';

  @override
  String get adminPackagesFoot => 'Para a box toda: todo shell e agente tem. Deslize um para remover.';

  @override
  String get adminPackageAdd => 'Adicionar à box';

  @override
  String get adminRemove => 'Remover';

  @override
  String adminRemoveTitle(String name) {
    return 'Remover $name?';
  }

  @override
  String get adminPackageRemoveBody =>
      'Shells e agentes da box deixam de encontrá-lo. A stack de um projeto mantém a própria cópia.';

  @override
  String get adminPackageInstalled => 'Instalado';

  @override
  String get adminVersion => 'Versão';

  @override
  String get adminSearching => 'Buscando…';

  @override
  String get adminAddonsAgentsHead => 'AGENTES';

  @override
  String get adminAddonsServicesHead => 'SERVIÇOS';

  @override
  String get adminAddonsAgentsFoot => 'Um agente desligado sai de Nova sessão; as abas abertas continuam.';

  @override
  String adminAddonsRestartFoot(String names) {
    return 'Ligar ou desligar $names reinicia o serviço web da box por um momento: este app reconecta sozinho.';
  }

  @override
  String get adminModelsRunsOn => 'Roda em';

  @override
  String get adminModelsHeadroom => 'Memória livre';

  @override
  String adminModelsHeadroomValue(String free, String total) {
    return '$free de $total';
  }

  @override
  String get adminModelsHead => 'MODELOS';

  @override
  String adminModelState(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'loaded': 'Carregado',
      'downloaded': 'Baixado',
      'missing': 'Não baixado',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String get adminModelDefault => 'Padrão';

  @override
  String get adminModelsFoot => 'Toque num modelo para carregar, descarregar ou remover.';

  @override
  String get adminModelAdd => 'Adicionar um modelo';

  @override
  String get adminModelLoad => 'Carregar';

  @override
  String get adminModelUnload => 'Descarregar';

  @override
  String get adminModelMakeDefault => 'Tornar padrão';

  @override
  String adminModelRemoveBody(String size) {
    return 'Apaga o arquivo de $size da box. Baixar de novo leva um tempo.';
  }

  @override
  String adminModelSheetMessage(String size, String need) {
    return '$size · precisa de $need de memória';
  }

  @override
  String get adminModelsUnavailable => 'Os modelos locais estão desligados. Ligue o addon local-models para usar.';

  @override
  String get adminModelSearch => 'Buscar no Hugging Face';

  @override
  String get adminModelSearchHint => 'Digite o nome de um modelo: qwen3, gemma, llama.';

  @override
  String get adminModelFits => 'Cabe';

  @override
  String get adminModelTooBig => 'Grande demais';

  @override
  String get adminModelFile => 'Arquivo';

  @override
  String get adminModelSize => 'Tamanho';

  @override
  String get adminModelNeeds => 'Precisa de';

  @override
  String get adminModelFreeNow => 'Memória da box';

  @override
  String adminModelHeadroomOk(String need, String total) {
    return 'Cabe: precisa de $need dos $total da box.';
  }

  @override
  String adminModelHeadroomNo(String need, String total) {
    return 'Não cabe: precisa de $need e a box tem $total. Rodaria devagar, se rodar.';
  }

  @override
  String adminModelDownload(String size) {
    return 'Baixar $size';
  }

  @override
  String get adminModelDownloadAnyway => 'Baixar mesmo assim';

  @override
  String get adminRestartTitle => 'Reiniciar a box?';

  @override
  String get adminRestartBody => 'As sessões em execução terminam; as abas fixadas voltam. Este app reconecta sozinho.';

  @override
  String get adminRestartConfirm => 'Reiniciar';

  @override
  String get adminRestartGoing => 'Reiniciando a box…';

  @override
  String get adminRestartWaiting => 'Esperando a box responder de novo…';

  @override
  String get adminRestartBack => 'A box voltou';

  @override
  String get adminRestartNote => 'Isto volta sozinho: você pode sair desta tela.';

  @override
  String get inboxSysopAsks => 'O Sysop pede';

  @override
  String get inboxAgentsAsk => 'Agentes pedem';

  @override
  String get inboxProjectsAsk => 'Projetos pedem';

  @override
  String get inboxOpenLens => 'Abre a Lens dele, para responder lá';

  @override
  String get sysopChatMenu => 'Mais';

  @override
  String get usageNeverTitle => 'Nenhum uso ainda';

  @override
  String get usageNeverBody =>
      'Cada pedido que um agente faz a um modelo conta aqui, em tokens e em dólares a preço de tabela.';

  @override
  String usageSoFar(String size) {
    String _temp0 = intl.Intl.selectLogic(size, {
      'hour': 'Nesta hora, até agora',
      'week': 'Nesta semana, até agora',
      'other': 'Hoje, até agora',
    });
    return '$_temp0';
  }

  @override
  String usageTickNow(String size) {
    String _temp0 = intl.Intl.selectLogic(size, {'hour': 'Agora', 'week': 'Esta semana', 'other': 'Hoje'});
    return '$_temp0';
  }

  @override
  String usageChartScale(String value) {
    return 'Linha do topo, $value';
  }

  @override
  String get hubWorktrees => 'Worktrees';

  @override
  String get hubWorktreesPick => 'Abrir uma worktree';

  @override
  String hubWorktreeAction(String repo, String branch, String base) {
    return '$repo · $branch → $base';
  }

  @override
  String get hubConnectionHead => 'CONEXÃO';

  @override
  String hubHeaderVersion(String version) {
    return 'SwarmBox $version';
  }

  @override
  String get settingsHubRowDetail => 'Conexão, previews, uso e configurações da box';

  @override
  String get settingsAboutAppSection => 'SOBRE O APP';

  @override
  String get staleLost => 'A box saiu do ar. Mostrando o que ela disse por último.';

  @override
  String get staleShowing => 'Mostrando o que a box disse por último';

  @override
  String get staleDetails => 'Detalhes';

  @override
  String get staleDockOffline => 'Fora do ar: não dá para enviar';

  @override
  String staleLastSeen(DateTime time) {
    final intl.DateFormat timeDateFormat = intl.DateFormat.Hm(localeName);
    final String timeString = timeDateFormat.format(time);

    return 'TERMINAL · visto às $timeString';
  }

  @override
  String get staleLastSeenUnknown => 'TERMINAL · visto antes';

  @override
  String stalePreviewsCount(int count, DateTime time) {
    final intl.DateFormat timeDateFormat = intl.DateFormat.Hm(localeName);
    final String timeString = timeDateFormat.format(time);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count no ar às $timeString',
      one: '1 no ar às $timeString',
      zero: 'nenhuma no ar às $timeString',
    );
    return '$_temp0';
  }

  @override
  String get viewerJsonCopyValue => 'Copiar valor';

  @override
  String get viewerJsonCopyPath => 'Copiar caminho';

  @override
  String get viewerJsonExpandAll => 'Expandir tudo';

  @override
  String get viewerJsonCollapseAll => 'Recolher tudo';

  @override
  String viewerTableRows(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count linhas', one: '1 linha');
    return '$_temp0';
  }

  @override
  String viewerTableRowsCut(int count) {
    return 'Primeiras $count linhas';
  }

  @override
  String viewerTableMoreColumns(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'mais $count colunas',
      one: 'mais 1 coluna',
    );
    return '$_temp0';
  }

  @override
  String get cardStuckWhy => 'Por que pode estar travado';

  @override
  String get loadingLabel => 'Carregando';

  @override
  String get loadingSlow => 'Está demorando mais que o normal';

  @override
  String get loadingDetails => 'Detalhes da conexão';

  @override
  String get loadingRetry => 'Tentar de novo';

  @override
  String get lensModeLabel => 'Para onde vão suas palavras';

  @override
  String get lensModeSysop => 'Pelo sysop';

  @override
  String get lensModeDirect => 'Direto ao agente';

  @override
  String get lensComposerSysop => 'Diga ao sysop…';

  @override
  String get lensComposerDirect => 'Digite para o agente…';

  @override
  String get lensDialogAllowSession => 'Permitir nesta sessão';

  @override
  String get lensDialogHoldSession => 'Segure para permitir nesta sessão';

  @override
  String get lensDialogSayAnother => 'Dizer de outro jeito…';

  @override
  String lensDialogKeysTitle(String agent) {
    return 'Teclas de $agent';
  }

  @override
  String get lensLastSeenWorking => 'Visto trabalhando por último';

  @override
  String lensLastSeenWorkingAt(int progress) {
    return 'Visto trabalhando por último · $progress%';
  }

  @override
  String lensLastSeenTime(String what, DateTime time) {
    final intl.DateFormat timeDateFormat = intl.DateFormat.Hm(localeName);
    final String timeString = timeDateFormat.format(time);

    return '$what às $timeString';
  }

  @override
  String get stuckOpen => 'Abrir terminal';

  @override
  String get stuckOpenLine => 'Veja o que a tela mostra agora';

  @override
  String get stuckNudge => 'Cutucar';

  @override
  String get stuckNudgeLine => 'Envia Enter, caso esteja esperando um';

  @override
  String get stuckAsk => 'Pedir ao Sysop que olhe';

  @override
  String get stuckAskLine => 'Ele lê a tela e conta o que vê';

  @override
  String stuckAskGoal(String name) {
    return '$name pode estar travado: está em silêncio há um tempo. Olhe a tela e me diga o que está fazendo.';
  }

  @override
  String stuckAsked(String name) {
    return 'Pedido ao Sysop que olhe $name';
  }

  @override
  String stuckNudged(String name) {
    return 'Enter enviado a $name';
  }

  @override
  String get stuckInterruptLine => 'Para o que está fazendo agora; a sessão continua aberta';

  @override
  String stuckInterruptTitle(String name) {
    return 'Interromper $name?';
  }

  @override
  String get stuckInterruptBody =>
      'Para o que está fazendo agora, como o Escape faria. A sessão continua aberta e você pode dizer o que fazer em seguida.';

  @override
  String get newSessionAgent => 'Agente';

  @override
  String get newSessionWhere => 'Onde';

  @override
  String get newSessionWorktreeSwitch => 'Trabalhar em uma nova worktree';

  @override
  String get newSessionWorktreeFootOn =>
      'Uma branch e uma pasta só dela, ao lado do checkout principal: nada do que fizer toca o checkout até você fazer merge.';

  @override
  String get newSessionWorktreeFootOff => 'Trabalha na própria pasta, na branch atual.';

  @override
  String get newSessionWorktreeFootAsk =>
      'Trabalha na própria pasta; se um agente já trabalha ali, a box pergunta antes.';

  @override
  String get newSessionDefault => 'Padrão';

  @override
  String get newSessionRecent => 'Recentes';

  @override
  String get newSessionRepositories => 'Repositórios';

  @override
  String get newSessionFolders => 'Outros lugares';

  @override
  String get newSessionHome => 'Pasta pessoal';

  @override
  String get newSessionAnotherFolder => 'Outra pasta…';

  @override
  String newSessionWhole(String repo) {
    return 'Todo o $repo';
  }

  @override
  String get newSessionParts => 'Partes';

  @override
  String newSessionPartsOf(String repo) {
    return 'Partes de $repo';
  }

  @override
  String get newSessionPartsFoot => 'Comece em uma parte do repositório, com a pasta e a stack dela.';

  @override
  String get newSessionNoFolders => 'Nenhuma pasta dentro';

  @override
  String get newSessionUseFolder => 'Usar esta pasta';

  @override
  String get newSessionNewFolder => 'Nova pasta…';

  @override
  String get newSessionNewFolderTitle => 'Nova pasta';

  @override
  String get newSessionNewFolderName => 'Nome';

  @override
  String get newSessionNewFolderHint => 'meu-app';

  @override
  String get newSessionNewFolderIn => 'Em';

  @override
  String get newSessionNewFolderFoot => 'A box cria a pasta quando a sessão começa; nada é criado antes.';

  @override
  String newSessionNewFolderWillMake(String path) {
    return 'Cria $path';
  }

  @override
  String get newSessionNewFolderOnlyName => 'Só o nome: onde ela fica é o Em.';

  @override
  String get newSessionNewFolderNotAName => 'Isso não é um nome de pasta.';

  @override
  String newSessionNewFolderThere(String path) {
    return '$path já existe.';
  }

  @override
  String get newSessionNewFolderUseThere => 'Usar essa pasta';

  @override
  String get newSessionNewFolderUse => 'Usar este nome';

  @override
  String get newSessionNewFolderPutHere => 'Criar aqui';

  @override
  String newSessionNewPlace(String place) {
    return '$place · nova';
  }

  @override
  String get newSessionGitInit => 'git init';

  @override
  String newSessionGitInitFootOn(String path) {
    return '$path nasce como repositório, ainda sem commits: o agente já pode versionar desde a primeira mudança.';
  }

  @override
  String newSessionGitInitFootOff(String path) {
    return '$path é uma pasta simples, sem git.';
  }

  @override
  String newSessionCreateAndStart(String place, String kind) {
    return 'Criar $place e iniciar $kind';
  }

  @override
  String newSessionCreateAndOpenShell(String place) {
    return 'Criar $place e abrir um shell';
  }

  @override
  String newSessionFolderExists(String path) {
    return '$path já existe: escolha a pasta em Onde, ou outro nome.';
  }

  @override
  String newSessionFolderFailed(String path) {
    return 'A box não conseguiu criar $path.';
  }

  @override
  String get newSessionGitInitFailed =>
      'O git init falhou, então a box não guardou nada. Tente de novo, ou desligue o git init.';

  @override
  String get newSessionPickTitle => 'Escolha uma pasta';

  @override
  String get newSessionRefused => 'A box não iniciou';

  @override
  String get newSessionOpenExisting => 'Abrir o que já existe';

  @override
  String get newSessionUseWorktree => 'Iniciar em uma nova worktree';

  @override
  String newSessionStarted(String kind, String place) {
    return '$kind iniciado em $place';
  }

  @override
  String newSessionAgentLine(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'claude': 'O agente de código da Anthropic',
      'codex': 'O agente de código da OpenAI',
      'agy': 'O agente Antigravity do Google',
      'opencode': 'Código aberto, qualquer modelo',
      'shell': 'Um terminal, sem agente',
      'other': 'Um agente desta box',
    });
    return '$_temp0';
  }

  @override
  String get folderSortSize => 'Tamanho';

  @override
  String get folderViewOptions => 'Opções de exibição';

  @override
  String get folderViewList => 'Lista';

  @override
  String get folderViewGrid => 'Ícones';

  @override
  String get folderSearch => 'Buscar nesta pasta';

  @override
  String get folderSearchClose => 'Fechar a busca';

  @override
  String folderNoMatch(String query) {
    return 'Nenhum resultado para “$query”';
  }

  @override
  String get folderNoMatchHint => 'A busca olha só os nomes desta pasta.';

  @override
  String get folderPathHint => 'Mostrar o caminho';

  @override
  String get folderSwipeCopy => 'Copiar';

  @override
  String get folderSwipeSysop => 'Sysop';

  @override
  String get viewerImageMenu => 'Mais';

  @override
  String get viewerImageInfo => 'Informações';

  @override
  String get viewerImageDimensions => 'Dimensões';

  @override
  String viewerImagePixels(int width, int height) {
    return '$width × $height px';
  }

  @override
  String get viewerImageSize => 'Tamanho';

  @override
  String get viewerImageModified => 'Modificado';

  @override
  String get worktreeRowMerge => 'Merge';

  @override
  String get worktreeRowResolve => 'Resolver';

  @override
  String worktreeRowCommits(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count commits',
      one: '1 commit',
      zero: 'nada para merge',
    );
    return '$_temp0';
  }

  @override
  String worktreeRowMergeTitle(String branch, String base) {
    return 'Fazer merge de $branch em $base?';
  }

  @override
  String worktreeRowMergeBody(int count, String base) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Os $count commits vão',
      one: 'O commit vai',
    );
    return '$_temp0 para $base. A worktree continua.';
  }

  @override
  String get worktreeRowMergeOk => 'Fazer merge';

  @override
  String get voiceSpeakTo => 'FALAR COM';

  @override
  String get voiceHintTap => 'Deslize para descartar';

  @override
  String get voiceHintHeld => 'Deslize para descartar, solte para enviar';

  @override
  String get voiceHintLetGo => 'Solte para descartar';

  @override
  String get voiceSend => 'Enviar';

  @override
  String voiceLanguage(String language) {
    return 'Fala em $language';
  }

  @override
  String get voiceMicSettings => 'Ajustes';

  @override
  String get voiceDeniedWeb => 'Permita nas configurações do site no navegador e toque no microfone de novo.';

  @override
  String voiceSpeakDirectHint(String agent) {
    return 'Segure para falar direto com $agent';
  }

  @override
  String get notifTurnOnIos => 'Ativar em Ajustes';

  @override
  String get notifTurnOnAndroid => 'Ativar em Configurações';

  @override
  String get notifSendTest => 'Enviar uma notificação de teste';

  @override
  String get notifTestTitle => 'Notificação de teste';

  @override
  String get notifTestBody => 'As notificações estão ativadas. É assim que a box vai avisar você.';

  @override
  String refreshUpdated(DateTime time) {
    final intl.DateFormat timeDateFormat = intl.DateFormat.Hm(localeName);
    final String timeString = timeDateFormat.format(time);

    return 'Atualizado às $timeString';
  }

  @override
  String get usageUnitDollars => '\$';

  @override
  String get usageUnitLabel => 'Unidade';

  @override
  String get viewerDiagramShow => 'Mostrar diagrama';

  @override
  String get viewerDiagramFullScreen => 'Tela cheia';

  @override
  String get viewerDiagramShare => 'Compartilhar como imagem';

  @override
  String get viewerDiagramDrawing => 'Desenhando o diagrama…';

  @override
  String viewerDiagramFailed(String error) {
    return 'Não foi possível desenhar este diagrama: $error';
  }

  @override
  String get viewerDiagramFileName => 'diagrama';

  @override
  String viewerHtmlPage(String name) {
    return 'Página web $name';
  }

  @override
  String get viewerHtmlShowPage => 'Mostrar página';

  @override
  String get demoStoryEndTitle => 'Você comandou uma box pelo telefone';

  @override
  String get demoStoryEndBody =>
      'Você deu um objetivo, permitiu um comando arriscado segurando o botão e fez o merge do trabalho. A sua box funciona do mesmo jeito.';

  @override
  String get demoStoryEndConnect => 'Conectar a sua box';

  @override
  String get demoStoryEndStay => 'Continuar explorando';

  @override
  String get terminalLiveJump => 'Voltar ao vivo';

  @override
  String get lensStuckAction => 'O que fazer';

  @override
  String get lensStuckHint => 'Mostra por que pode estar travado e as saídas';

  @override
  String get lensOpenTerminal => 'Abrir terminal';

  @override
  String get summaryNoneStuck => 'Nenhum resumo ainda. Abra o terminal para ver onde ele parou.';

  @override
  String get homeSysopCardHint => 'Abre a conversa';

  @override
  String get shortSideJumpToLive => 'Voltar ao vivo';

  @override
  String get shortSideSysopExpand => 'Mostrar o cartão inteiro';

  @override
  String get shortSideSysopCollapse => 'Mostrar menos';

  @override
  String get searchPlaceholder => 'Agentes, repos, arquivos, ações';

  @override
  String get searchTitle => 'Buscar';

  @override
  String get searchCancel => 'Cancelar';

  @override
  String get searchClear => 'Limpar busca';

  @override
  String searchNoResults(String query) {
    return 'Nada encontrado para \"$query\".';
  }

  @override
  String get searchNoResultsHint =>
      'Tente o nome de um agente, repositório ou arquivo, ou uma ação como Previews ou Uso.';

  @override
  String get searchSectionRecent => 'RECENTES';

  @override
  String get searchSectionAgents => 'AGENTES';

  @override
  String get searchSectionShells => 'SHELLS';

  @override
  String get searchSectionParked => 'PAUSADAS';

  @override
  String get searchSectionRepos => 'REPOSITÓRIOS';

  @override
  String get searchSectionFiles => 'ARQUIVOS';

  @override
  String get searchSectionActions => 'AÇÕES';

  @override
  String searchNewAgentIn(String repo) {
    return 'Novo agente em $repo';
  }

  @override
  String get searchActionNewSession => 'Nova sessão';

  @override
  String get searchActionNewSessionSub => 'Abrir um novo agente ou shell';

  @override
  String get searchActionPreviews => 'Previews';

  @override
  String get searchActionPreviewsSub => 'Servidores de desenvolvimento da box';

  @override
  String get searchActionUsage => 'Uso';

  @override
  String get searchActionUsageSub => 'Tokens e gasto por agente ou modelo';

  @override
  String get searchActionNewConversation => 'Nova conversa';

  @override
  String get searchActionNewConversationSub => 'Reiniciar a conversa do Sysop';

  @override
  String get searchActionStopSysop => 'Parar o Sysop';

  @override
  String get searchActionStopSysopSub => 'Encerrar o turno atual do Sysop';

  @override
  String get quickActionNewSession => 'Nova sessão';

  @override
  String get quickActionSpeak => 'Falar com o Sysop';

  @override
  String get quickActionInbox => 'Caixa de entrada';

  @override
  String get edgeFadeScrollsSideways => 'Rola para os lados';

  @override
  String get sysopActSegConversation => 'Conversa';

  @override
  String get sysopActSegActivity => 'Atividade';

  @override
  String get sysopActAutomationsHead => 'AUTOMAÇÕES';

  @override
  String get sysopActAutomationsNone =>
      'Nenhuma. Peça ao Sysop para fazer algo todo dia, ou quando um agente terminar.';

  @override
  String get sysopActAutomationsFoot => 'Deslize uma linha para pausar, retomar ou encerrar.';

  @override
  String sysopActKind(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {'trigger': 'Gatilho', 'other': 'Agendamento'});
    return '$_temp0';
  }

  @override
  String sysopActNext(String age) {
    return 'próxima em $age';
  }

  @override
  String sysopActRuns(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'executou $n vezes',
      one: 'executou uma vez',
      zero: 'ainda não executou',
    );
    return '$_temp0';
  }

  @override
  String get sysopActPaused => 'pausada';

  @override
  String get sysopActEnded => 'encerrada';

  @override
  String get sysopActPause => 'Pausar';

  @override
  String get sysopActResume => 'Retomar';

  @override
  String get sysopActEnd => 'Encerrar';

  @override
  String get sysopActEndTitle => 'Encerrar esta automação?';

  @override
  String sysopActEndBody(String what) {
    return '“$what” para de vez. Para parar só por um tempo, use Pausar.';
  }

  @override
  String get sysopActPausedDone => 'Pausada';

  @override
  String get sysopActResumedDone => 'Retomada';

  @override
  String get sysopActEndedDone => 'Encerrada';

  @override
  String get sysopActNotesHead => 'NOTAS';

  @override
  String get sysopActNotesNone => 'Nenhuma nota. O Sysop guarda aqui o que deve lembrar entre conversas.';

  @override
  String get sysopActNotesFoot => 'O que o Sysop guarda entre conversas; Nova conversa as mantém.';

  @override
  String get sysopActDelete => 'Apagar';

  @override
  String sysopActDeleteTitle(String name) {
    return 'Apagar a nota $name?';
  }

  @override
  String get sysopActDeleteBody => 'O Sysop esquece esta nota, nesta conversa e nas próximas.';

  @override
  String sysopActDeleted(String name) {
    return '$name esquecida';
  }

  @override
  String get sysopActEventsHead => 'EVENTOS';

  @override
  String get sysopActEventsNone =>
      'Nada ainda. Quando o Sysop escrever o contexto de um repositório, der nome a uma aba, executar uma automação ou notificar você, aparece aqui.';

  @override
  String sysopActEventsNoneIn(String repo) {
    return 'Nada em $repo.';
  }

  @override
  String get sysopActAllRepos => 'Tudo';

  @override
  String get sysopActFilterLabel => 'Mostrar eventos de';

  @override
  String get sysopActRenamed => 'Renomeou uma aba';

  @override
  String sysopActContext(String phase, String repo) {
    String _temp0 = intl.Intl.selectLogic(phase, {
      'started': 'Escrevendo o contexto de $repo…',
      'failed': 'Não foi possível escrever o contexto de $repo',
      'other': 'Escreveu o contexto de $repo',
    });
    return '$_temp0';
  }

  @override
  String get sysopActARepo => 'um repositório';

  @override
  String sysopActAutomation(String phase) {
    String _temp0 = intl.Intl.selectLogic(phase, {
      'skipped': 'Pulou uma execução',
      'ended': 'Uma automação terminou',
      'other': 'Executou uma automação',
    });
    return '$_temp0';
  }

  @override
  String sysopActNotify(String level) {
    String _temp0 = intl.Intl.selectLogic(level, {
      'urgent': 'Notificação urgente',
      'warn': 'Aviso',
      'other': 'Notificação',
    });
    return '$_temp0';
  }

  @override
  String get sysopActOther => 'Algo que o Sysop fez';

  @override
  String sysopActTook(int s) {
    return 'em $s s';
  }

  @override
  String get sysopActOpenAgent => 'Abre o agente';

  @override
  String get settingsSysopHead => 'SYSOP';

  @override
  String get sysopBrain => 'Cérebro';

  @override
  String get sysopModel => 'Modelo';

  @override
  String get sysopCountdown => 'Contagem antes de agir';

  @override
  String get sysopSummaries => 'Resumos';

  @override
  String get sysopAutomatic => 'Automático';

  @override
  String get sysopBrainCustom => 'Comando próprio';

  @override
  String get sysopBrainLocal => 'Modelo local';

  @override
  String get sysopBrainAutoDetail => 'A box escolhe um agente instalado';

  @override
  String get sysopBrainCustomDetail => 'Definido na box como comando; escolha outro para trocar';

  @override
  String get sysopBrainFoot =>
      'O agente com que o sysop pensa. Fica na box, para todos os aparelhos; vale a partir do próximo objetivo do sysop.';

  @override
  String get sysopModelFoot =>
      'O modelo que o cérebro usa; Automático deixa o cérebro escolher. Vale a partir do próximo objetivo do sysop.';

  @override
  String get sysopCountdownFoot =>
      'Antes de uma ação que faz sozinho, o sysop conta, e você pode impedir. As ações que ele pergunta esperam por você.';

  @override
  String get sysopSummariesFoot => 'A linha curta sob cada agente na Home, escrita pelo sysop.';

  @override
  String get sysopCountdownNone => 'Na hora';

  @override
  String sysopCountdownSeconds(String seconds) {
    return '$seconds s';
  }

  @override
  String get sysopCountdown0 => 'Age assim que decide, sem tempo para impedir';

  @override
  String get sysopCountdown2 => 'Uma olhada, para pegar um deslize';

  @override
  String get sysopCountdown4 => 'Tempo para ler o que vai fazer';

  @override
  String get sysopCountdown8 => 'Tempo para ler e impedir';

  @override
  String get sysopCountdown15 => 'Tempo para pensar';

  @override
  String get sysopCountdownOnBox => 'Definido na box';

  @override
  String get sysopSummariesAlways => 'Sempre';

  @override
  String get sysopSummariesNever => 'Nunca';

  @override
  String get sysopSummariesAutoDetail => 'Enquanto um aparelho acompanha a box';

  @override
  String get sysopSummariesAlwaysDetail => 'Mesmo sem ninguém acompanhando; usa mais o cérebro';

  @override
  String get sysopSummariesNeverDetail => 'Os cartões mostram o título do próprio agente';

  @override
  String get sysopAutoname => 'Nomear sessões automaticamente';

  @override
  String get sysopAutonameFoot => 'O sysop dá a cada sessão nova um nome curto a partir do que ela faz.';

  @override
  String get sysopAutocontext => 'Escrever o contexto dos repos';

  @override
  String get sysopAutocontextFoot =>
      'O sysop mantém o contexto de cada repositório em dia enquanto os agentes trabalham nele.';

  @override
  String get sysopSettingsFoot => 'Ficam na box, para todos os aparelhos.';

  @override
  String get sysopSettingsWhere => 'Mudam na box; este aparelho só mostra.';

  @override
  String get sysopSettingsNone => 'A box não oferece opções.';

  @override
  String get repoContextTitle => 'Contexto';

  @override
  String repoContextWritten(String age) {
    return 'Escrito há $age';
  }

  @override
  String get repoContextWrittenNow => 'Escrito agora mesmo';

  @override
  String repoContextFrom(String commit) {
    return 'a partir de $commit';
  }

  @override
  String get repoContextAbout => 'Os novos agentes daqui começam com esta orientação, escrita pelo Sysop.';

  @override
  String get repoContextCut => 'Só os primeiros 256 KB aparecem.';

  @override
  String get repoContextNoneTitle => 'Ainda sem contexto';

  @override
  String get repoContextNoneBody =>
      'O Sysop escreve um quando um agente começa aqui. Escreva agora e todo agente que começar depois o lê primeiro.';

  @override
  String get repoContextFirstWriting => 'O Sysop está escrevendo o primeiro; ele aparece aqui quando ficar pronto.';

  @override
  String get repoContextFailedTitle => 'A última escrita falhou';

  @override
  String get repoContextLoadFailed => 'Não foi possível ler o contexto';

  @override
  String get repoContextUnsupported => 'Esta box ainda não mostra o contexto do repositório: atualize-a.';

  @override
  String get repoContextRetry => 'Tentar de novo';

  @override
  String get repoContextRewrite => 'Reescrever';

  @override
  String get repoContextWrite => 'Escrever o contexto';

  @override
  String repoContextConfirmTitle(String name) {
    return 'Reescrever o contexto de $name?';
  }

  @override
  String get repoContextConfirmBody =>
      'O Sysop lê o repositório de novo e escreve uma nova orientação. Leva um ou dois minutos; os agentes que começarem depois leem a nova, os que já rodam ficam com a sua.';

  @override
  String get repoContextConfirm => 'Reescrever';

  @override
  String repoContextWriting(String elapsed) {
    return 'O Sysop está escrevendo… $elapsed';
  }

  @override
  String get repoContextWritingSpoken => 'O Sysop está escrevendo o contexto';

  @override
  String get repoContextDone => 'Contexto reescrito';

  @override
  String get repoContextFailed => 'O Sysop não conseguiu escrevê-lo';

  @override
  String get repoContextSlow => 'Ainda escrevendo: puxe para baixo mais tarde para ver o novo';

  @override
  String get repoContextNone => 'nenhum';

  @override
  String a11yAgentStuck(String name) {
    return '$name pode estar travado';
  }

  @override
  String get goalFootIncomplete => 'Não terminou';

  @override
  String goalFailedQuotaUntil(String time) {
    return 'sem cota até $time';
  }

  @override
  String goalFailedWhyQuotaUntil(String time) {
    return 'O sysop está sem cota até $time.';
  }

  @override
  String goalFailedBack(String code, String time) {
    String _temp0 = intl.Intl.selectLogic(code, {
      'brainQuota': 'cota de volta às $time',
      'brainLogin': 'login de volta às $time',
      'other': 'funcionando de novo às $time',
    });
    return '$_temp0';
  }

  @override
  String get goalIncompleteTitle => 'Este objetivo não terminou';

  @override
  String get goalTryAgain => 'Tentar de novo';

  @override
  String runsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count execuções', one: '1 execução');
    return '$_temp0';
  }

  @override
  String runsNumbers(String range) {
    return 'execuções $range';
  }

  @override
  String rowChanges(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count mudanças', one: '1 mudança');
    return '$_temp0';
  }

  @override
  String get runWorking => 'trabalhando…';

  @override
  String get runQueued => 'na fila';

  @override
  String rowFailedLine(String why) {
    return 'falhou: $why';
  }

  @override
  String rowEarlierNews(int count) {
    return '+$count anteriores';
  }

  @override
  String get rowStopRun => 'Parar esta execução';

  @override
  String get rowStopRunLine => 'O agendamento mantém as próximas execuções';

  @override
  String get rowStopped => 'Execução parada';

  @override
  String sharedSchedules(int count) {
    return '$count agendamentos';
  }

  @override
  String get sharedSheetTitle => 'Agendamentos sem novidade';

  @override
  String get sysopDownTitle => 'Sysop parado · reiniciando…';

  @override
  String get sysopDownBody => 'Ele volta sozinho. Sua conversa fica aqui.';

  @override
  String sysopActPausedBy(String who) {
    String _temp0 = intl.Intl.selectLogic(who, {
      'user': 'pausado por você',
      'sysop': 'pausado pelo sysop',
      'phone': 'pausado pelo celular',
      'brain': 'pausado: o sysop está sem cota',
      'other': 'pausado',
    });
    return '$_temp0';
  }

  @override
  String sysopActRunOf(int run, int max) {
    return 'execução $run de $max';
  }

  @override
  String sysopActFailedRuns(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count falharam', one: '1 falhou');
    return '$_temp0';
  }

  @override
  String get sysopActInstructions => 'Instruções';

  @override
  String get sysopActUndo => 'Desfazer';

  @override
  String get sysopActRestored => 'Restaurado';
}
