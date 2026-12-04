// The Web Studio's words of the `preview` namespace: t('preview.<key>'). Every locale has the same keys, placeholders and plural forms
// (tests/fast/test_ui_i18n.py); en-US is the fallback of a missing key.
export default {
  'en-US': {
    branch_vs_base: '{branch} vs {base}',
    check_output: 'Check output',
    loading: 'Loading…',
    loading_diff: 'Loading diff…',
    error: 'Error',
    diff_failed: 'Unable to load diff.',
    diff_title: 'Diff',
    truncated: 'truncated',
    fetch_failed: 'Failed to fetch diff from server.',
  },
  'pt-BR': {
    branch_vs_base: '{branch} comparada a {base}',
    check_output: 'Saída da verificação',
    loading: 'Carregando…',
    loading_diff: 'Carregando diff…',
    error: 'Erro',
    diff_failed: 'Não foi possível carregar o diff.',
    diff_title: 'Diff',
    truncated: 'truncado',
    fetch_failed: 'Não foi possível buscar o diff no servidor.',
  },
};
