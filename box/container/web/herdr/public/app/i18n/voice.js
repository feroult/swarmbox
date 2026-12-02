// The Web Studio's words of the `voice` namespace: t('voice.<key>'). Every locale has the same keys, placeholders and plural forms
// (tests/fast/test_ui_i18n.py); en-US is the fallback of a missing key.
export default {
  'en-US': {
    mic_listening: 'Listening',
    mic_speak: 'Speak',
    hint_whisper: 'tap · whisper',
    needs_https: 'Microphone needs HTTPS or localhost.',
    cannot_record: 'Browser cannot record audio.',
    mic_error: 'Microphone error: {error}',
    too_short: 'Too short — tap Speak, talk, then tap Send.',
    nothing_heard: 'Nothing heard.',
    no_listener: 'Nobody is listening (is Sysop running?).',
    service_failed: 'Voice service failed.',
    request_failed: 'Voice request failed.',
    install_addon: 'Install the voice addon (`swarmbox addon install voice`) for local Whisper.',
    speech_unavailable: 'Speech recognition unavailable.',
  },
  'pt-BR': {
    mic_listening: 'Ouvindo',
    mic_speak: 'Falar',
    hint_whisper: 'toque · whisper',
    needs_https: 'O microfone precisa de HTTPS ou localhost.',
    cannot_record: 'O navegador não consegue gravar áudio.',
    mic_error: 'Erro no microfone: {error}',
    too_short: 'Curto demais — toque em Falar, fale e toque em Enviar.',
    nothing_heard: 'Não ouvi nada.',
    no_listener: 'Ninguém está ouvindo (o Sysop está rodando?).',
    service_failed: 'O serviço de voz falhou.',
    request_failed: 'A requisição de voz falhou.',
    install_addon: 'Instale o addon de voz (`swarmbox addon install voice`) para usar o Whisper local.',
    speech_unavailable: 'Reconhecimento de fala indisponível.',
  },
};
