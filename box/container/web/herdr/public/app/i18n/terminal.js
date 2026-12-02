// The Web Studio's words of the `terminal` namespace: t('terminal.<key>'). Every locale has the same keys, placeholders and plural forms
// (tests/fast/test_ui_i18n.py); en-US is the fallback of a missing key.
export default {
  'en-US': {
    attach_failed: 'Image attach failed: {error}',
    attached_many: '✓ Attached {n} images',
    attached_one: '✓ Attached {name}',
    attaching_image: 'Attaching image…',
    attaching_images: 'Attaching {n} images…',
    ctx_behind_docs: 'Its docs changed since the last one · {s}s · the agent starts with the new one',
    ctx_behind_files: {
      one: '{n} file changed since the last one · {s}s · the agent starts with the new one',
      other: '{n} files changed since the last one · {s}s · the agent starts with the new one',
    },
    ctx_preparing: 'Preparing the context of {repo}',
    ctx_rewriting: 'Rewriting the context of {repo}',
    ctx_writing: 'The sysop is writing it · {s}s · the agent starts with it',
    loading_env: 'Loading the environment of {project}/',
    loading_env_sub: 'devenv · a new folder takes a few seconds · {s}s',
    no_image_paste: '{agent} does not take pasted images',
    skip_last: 'Start with the last one',
    this_repo: 'this repository',
  },
  'pt-BR': {
    attach_failed: 'Falha ao anexar a imagem: {error}',
    attached_many: '✓ {n} imagens anexadas',
    attached_one: '✓ {name} anexada',
    attaching_image: 'Anexando a imagem…',
    attaching_images: 'Anexando {n} imagens…',
    ctx_behind_docs: 'A documentação mudou desde o último · {s}s · o agente começa com o novo',
    ctx_behind_files: {
      one: '{n} arquivo mudou desde o último · {s}s · o agente começa com o novo',
      other: '{n} arquivos mudaram desde o último · {s}s · o agente começa com o novo',
    },
    ctx_preparing: 'Preparando o contexto de {repo}',
    ctx_rewriting: 'Reescrevendo o contexto de {repo}',
    ctx_writing: 'O Sysop está escrevendo · {s}s · o agente começa com ele',
    loading_env: 'Carregando o ambiente de {project}/',
    loading_env_sub: 'devenv · uma pasta nova leva alguns segundos · {s}s',
    no_image_paste: '{agent} não aceita imagens coladas',
    skip_last: 'Começar com o último',
    this_repo: 'este repositório',
  },
};
