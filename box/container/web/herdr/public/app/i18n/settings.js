// The Web Studio's words of the `settings` namespace: t('settings.<key>'). Every locale has the same keys, placeholders and plural
// forms (tests/fast/test_ui_i18n.py); en-US is the fallback of a missing key.
export default {
  'en-US': {
    badge_live: 'live',
    language_group: 'Language',
    language_auto_named: 'Auto ({name})',
    language_ui_title: 'Interface',
    language_ui_desc: 'The language of the Web Studio. Auto shows each browser in its own language; a choice applies to every device.',
    language_agent_title: 'Language with Agents',
    language_agent_desc: "The language of the prompts the buttons type to agents (Commit, Resolve, Verify) and of the Sysop's replies. Commit messages and code follow each repository's own conventions.",
    language_agent_same: 'Same as interface',
  },
  'pt-BR': {
    badge_live: 'ao vivo',
    language_group: 'Idioma',
    language_auto_named: 'Automático ({name})',
    language_ui_title: 'Interface',
    language_ui_desc: 'O idioma do Web Studio. No automático, cada navegador mostra o seu próprio idioma; uma escolha vale para todos os aparelhos.',
    language_agent_title: 'Idioma com os agentes',
    language_agent_desc: 'O idioma dos prompts que os botões digitam para os agentes (Commit, Resolver, Verificar) e das respostas do Sysop. Mensagens de commit e código seguem as convenções de cada repositório.',
    language_agent_same: 'Igual à interface',
  },
};
