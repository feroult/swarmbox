// The Web Studio's words of the `errors` namespace: t('errors.<key>'). Every locale has the same keys, placeholders and plural forms
// (tests/fast/test_ui_i18n.py); en-US is the fallback of a missing key.
//
// The keys are the `error` codes a failed call returns (errorText(d, fallback) in i18n.js): every code a server module sends
// (`error: '<code>'` in box/container/web/herdr/*.mjs) is here, or in UNWORDED below with the reason it is not
// (tests/fast/test_ui_i18n.py). A code whose server message carries the detail that matters (git_error, timeout...) is sent
// another way and left out, so its message shows.

// Codes no person sees, so they need no words.
export const UNWORDED = {
  no_icon: 'an agent icon an <img> asks for: a missing one shows no icon, not a message',
};

export default {
  'en-US': {
    // Tabs and pins
    no_such_tab: 'That tab no longer exists.',
    no_such_pin: 'That pinned session no longer exists.',
    bad_title: 'The title cannot be empty.',
    missing_cwd: 'The folder of this session no longer exists: {detail}',
    worktree_collision: 'Another agent is already using this folder.',
    no_answer_keys: 'This agent does not say how its dialog is answered: answer it in its terminal.',

    // Worktrees and Git
    not_a_worktree: 'This is not a linked Git worktree.',
    not_a_git_repo: 'This folder is not inside a Git repository: {detail}',
    no_commits: 'The repository has no commits yet: make an initial commit first.',
    no_git: 'Git is not installed.',
    bad_base: 'The base branch could not be found.',
    branch_exists: 'That branch already exists: {detail}',
    dirty_worktree: 'The worktree has uncommitted changes: commit them first.',
    dirty_base: 'The main repository has uncommitted changes: commit or stash them first.',
    detached_head: 'The repository is on a detached HEAD: check out a branch first.',
    nothing_to_merge: 'There are no commits to merge.',
    base_not_checked_out: 'The main repository is on another branch: switch branch there or open a PR.',
    merge_conflict: 'The merge has conflicts ({detail}): ask the agent to resolve them in the worktree.',
    sync_conflict: 'The sync has conflicts: ask the agent to resolve them in the worktree.',
    unmerged_commits: 'The worktree has commits that were not merged yet.',
    undo_unavailable: 'There is no recent merge that can be undone safely.',
    base_missing: 'The base branch of this worktree no longer exists (deleted or renamed).',
    no_remote: 'There is no upstream branch or origin remote.',
    no_verify_cmd: 'No verification command was found for this repository.',
    no_main_agent: 'No agent is open on main for this repository.',
    push_running: 'This repository is already being pushed.',

    // Folders and files
    not_a_dir: 'That folder cannot be read: {detail}',
    not_a_directory: 'That is not a folder.',
    not_a_file: 'That is a folder, not a file.',
    not_found: 'File or folder not found.',
    outside_root: 'That path is outside the workspace.',
    restricted_path: 'Access to this sensitive path is restricted.',
    invalid_path: 'An absolute path of an existing file is required.',
    invalid_url: 'Only http:// and https:// links are supported.',

    // Images
    empty_image: 'No image data was received.',
    unsupported_image: 'Unsupported image: use PNG, JPEG, WebP, GIF or BMP.',

    // Sysop and the box
    empty_goal: 'The goal cannot be empty.',
    empty_answer: 'The answer is empty.',
    approval_expired: 'That action is no longer waiting.',
    approve_failed: 'The action could not be approved.',
    veto_failed: 'The action could not be vetoed.',
    no_context: 'There is no repository context for that.',
    no_repo: 'That repository was not found.',
    unknown_theme: 'That theme does not exist.',
    unknown_addon: 'That addon does not exist.',
    unknown_project: 'That project is not known: {detail}',
    stack_status_failed: 'The stack status could not be read.',
    packages_list_failed: 'The packages of the box could not be read.',
    containers_status_failed: 'What the nested Podman holds could not be read: {detail}',
    bad_prune: 'That is not something to prune.',
    bad_api_mode: 'That is not a mode of the API service.',
    containers_api_failed: 'The mode of the API service could not be changed: {detail}',
    bad_remove: 'Give an image, a container or a volume by its name.',
    packages_search_failed: 'The search failed.',
    bad_search: 'Search with letters, digits and . _ + -',
    bad_packages: 'That is not a nixpkgs package name.',
    unknown_model: 'That model is not in the catalogue.',
    model_in_use: 'That model is the one of the settings: choose another before deleting it.',
    job_cancelled: 'Cancelled: nothing was changed.',
    job_not_cancellable: 'That action is not running, or cannot be cancelled.',
    models_not_installed: 'The local-models addon is not installed.',
    bad_model_ref: 'Give the address of one .gguf file of Hugging Face.',
    bad_model_name: 'A name is lower case letters, digits and . _ -, at most 41.',
    bad_model_search: 'Give what to search for (a model\'s name), or a repository as OWNER/NAME.',
    model_search_failed: 'Hugging Face could not be searched: {detail}',
    job_lost: 'The Web Studio restarted during the action: open Settings again to see how it ended.',

    // Calls the page makes on its own: a refusal means the page is out of date or was not opened from the box
    bad_arg: 'The request was incomplete: reload the page and try again.',
    bad_json: 'The request could not be read: reload the page and try again.',
    too_large: 'That is too large to send in one go.',
    bad_action: 'That action is not known: reload the page and try again.',
    unknown_action: 'That action is not known: reload the page and try again.',
    unknown_box_action: 'That box action is not known: reload the page and try again.',
    bad_usage_query: 'That usage filter is not valid: reload the page and try again.',
    bad_prefs: 'That preference was not saved: reload the page and try again.',
    bad_language: 'That language is not supported.',
    bad_origin: 'The call came from another site and was refused: open the Web Studio from its own address.',
    forbidden: 'Only a program inside the box can do that.',
    internal: 'Something went wrong in the Web Studio: reload the page and try again.',
    job_busy: 'That is running already: wait for it to finish.',
    upload_failed: 'The image was not received: it may be larger than 20 MB.',
    missing_path: 'That folder or file no longer exists.',

    // More of the Sysop
    sysop_goal_failed: "The Sysop couldn't take the goal: {detail}",
    bad_code: "That isn't an authorization code: paste the code the authorization page shows.",
    connect_not_waiting: 'No connect waits for a code any more: get a new link.',
    connect_failed: "The Sysop couldn't start the connect: {detail}",
    sysop_not_installed: "The Sysop isn't installed: add it in Settings › Sysop.",
    answer_failed: 'The answer was not sent: the question may no longer be waiting.',
    stop_failed: 'There was nothing to stop: the Sysop may have finished already.',
    session_create_failed: 'Could not create that Sysop session.',
    session_update_failed: 'Could not update that Sysop session.',
    automation_failed: 'That automation could not be changed: it may have ended already.',
    note_failed: 'That note could not be removed: it may be gone already.',

    // More of the box, its projects and worktrees
    box_status_failed: 'The status of the box could not be read: try again in a moment.',
    bad_box_path: 'Give the path of a SwarmBox checkout in the box.',
    usage_failed: 'The usage could not be read: try again in a moment.',
    orphan_project: 'That folder is no longer a worktree: remove the folder instead.',
    not_an_orphan: 'That folder is not a leftover worktree any more: refresh the list.',
    no_push_job: 'There is no push of this repository.',
    no_failed_push: 'There is no refused push to fix for this repository.',

    // More of the local models
    models_status_failed: 'The status of the local models could not be read: try again in a moment.',
    model_add_failed: 'The model could not be added: {detail}',
    model_unload_failed: 'The model could not be unloaded: {detail}',
    bad_model_params: 'That setting was not accepted: {detail}',
    bad_engine_backend: 'That is not an engine backend of the box.',
    bad_engine_version: 'That is not a release tag: use letters, digits and . _ -',
    engine_update_failed: 'The engine could not be updated: {detail}',
    engine_reset_failed: 'The engine could not be reset: {detail}',

    // A settings file that cannot be read is never replaced (state-file.mjs)
    state_damaged: 'This file is damaged, so it was not changed: {detail}',
  },
  'pt-BR': {
    // Tabs and pins
    no_such_tab: 'Essa aba não existe mais.',
    no_such_pin: 'Essa sessão fixada não existe mais.',
    bad_title: 'O título não pode ficar vazio.',
    missing_cwd: 'A pasta desta sessão não existe mais: {detail}',
    worktree_collision: 'Outro agente já está usando esta pasta.',
    no_answer_keys: 'Este agente não diz como responder ao diálogo dele: responda no terminal.',

    // Worktrees and Git
    not_a_worktree: 'Isto não é uma worktree Git vinculada.',
    not_a_git_repo: 'Esta pasta não está dentro de um repositório Git: {detail}',
    no_commits: 'O repositório ainda não tem commits: faça um commit inicial antes.',
    no_git: 'O Git não está instalado.',
    bad_base: 'A branch base não foi encontrada.',
    branch_exists: 'Essa branch já existe: {detail}',
    dirty_worktree: 'A worktree tem alterações sem commit: faça o commit antes.',
    dirty_base: 'O repositório principal tem alterações sem commit: faça commit ou stash antes.',
    detached_head: 'O repositório está em HEAD destacado: faça checkout de uma branch antes.',
    nothing_to_merge: 'Não há commits para fazer merge.',
    base_not_checked_out: 'O repositório principal está em outra branch: troque de branch lá ou abra um PR.',
    merge_conflict: 'O merge tem conflitos ({detail}): peça ao agente para resolvê-los na worktree.',
    sync_conflict: 'A sincronização tem conflitos: peça ao agente para resolvê-los na worktree.',
    unmerged_commits: 'A worktree tem commits que ainda não passaram por merge.',
    undo_unavailable: 'Não há merge recente que dê para desfazer com segurança.',
    base_missing: 'A branch base desta worktree não existe mais (foi apagada ou renomeada).',
    no_remote: 'Não há branch upstream nem remote origin.',
    no_verify_cmd: 'Nenhum comando de verificação foi encontrado para este repositório.',
    no_main_agent: 'Nenhum agente aberto na main deste repositório.',
    push_running: 'Já há um push deste repositório em andamento.',

    // Folders and files
    not_a_dir: 'Não dá para ler essa pasta: {detail}',
    not_a_directory: 'Isso não é uma pasta.',
    not_a_file: 'Isso é uma pasta, não um arquivo.',
    not_found: 'Arquivo ou pasta não encontrado.',
    outside_root: 'Esse caminho está fora do workspace.',
    restricted_path: 'O acesso a este caminho sensível é restrito.',
    invalid_path: 'É preciso o caminho absoluto de um arquivo existente.',
    invalid_url: 'Só links http:// e https:// são suportados.',

    // Images
    empty_image: 'Nenhum dado de imagem foi recebido.',
    unsupported_image: 'Imagem não suportada: use PNG, JPEG, WebP, GIF ou BMP.',

    // Sysop and the box
    empty_goal: 'O objetivo não pode ficar vazio.',
    empty_answer: 'A resposta está vazia.',
    approval_expired: 'Essa ação não está mais esperando.',
    approve_failed: 'Não deu para aprovar a ação.',
    veto_failed: 'Não deu para vetar a ação.',
    no_context: 'Não há contexto de repositório para isso.',
    no_repo: 'Esse repositório não foi encontrado.',
    unknown_theme: 'Esse tema não existe.',
    unknown_addon: 'Esse addon não existe.',
    unknown_project: 'Esse projeto não é conhecido: {detail}',
    stack_status_failed: 'Não deu para ler o status da stack.',
    packages_list_failed: 'Não deu para ler os pacotes da box.',
    containers_status_failed: 'Não deu para ler o que o Podman aninhado guarda: {detail}',
    bad_api_mode: 'Esse não é um modo do serviço da API.',
    containers_api_failed: 'Não deu para trocar o modo do serviço da API: {detail}',
    bad_prune: 'Isso não é algo para limpar.',
    bad_remove: 'Indique uma imagem, um container ou um volume pelo nome.',
    packages_search_failed: 'A busca falhou.',
    bad_search: 'Busque com letras, números e . _ + -',
    bad_packages: 'Isso não é um nome de pacote do nixpkgs.',
    unknown_model: 'Esse modelo não está no catálogo.',
    model_in_use: 'Esse é o modelo das configurações: escolha outro antes de apagá-lo.',
    job_cancelled: 'Cancelado: nada foi alterado.',
    job_not_cancellable: 'Essa ação não está rodando, ou não pode ser cancelada.',
    models_not_installed: 'O addon local-models não está instalado.',
    bad_model_ref: 'Informe o endereço de um arquivo .gguf do Hugging Face.',
    bad_model_name: 'Um nome tem letras minúsculas, dígitos e . _ -, até 41.',
    bad_model_search: 'Informe o que buscar (o nome de um modelo), ou um repositório como DONO/NOME.',
    model_search_failed: 'Não deu para buscar no Hugging Face: {detail}',
    job_lost: 'O Web Studio reiniciou durante a ação: abra Configurações de novo para ver como terminou.',

    // Calls the page makes on its own: a refusal means the page is out of date or was not opened from the box
    bad_arg: 'O pedido veio incompleto: recarregue a página e tente de novo.',
    bad_json: 'Não deu para ler o pedido: recarregue a página e tente de novo.',
    too_large: 'Isso é grande demais para enviar de uma vez.',
    bad_action: 'Essa ação não é conhecida: recarregue a página e tente de novo.',
    unknown_action: 'Essa ação não é conhecida: recarregue a página e tente de novo.',
    unknown_box_action: 'Essa ação da box não é conhecida: recarregue a página e tente de novo.',
    bad_usage_query: 'Esse filtro de uso não é válido: recarregue a página e tente de novo.',
    bad_prefs: 'Essa preferência não foi salva: recarregue a página e tente de novo.',
    bad_language: 'Esse idioma não é suportado.',
    bad_origin: 'A chamada veio de outro site e foi recusada: abra o Web Studio pelo endereço dele.',
    forbidden: 'Só um programa dentro da box pode fazer isso.',
    internal: 'Algo deu errado no Web Studio: recarregue a página e tente de novo.',
    job_busy: 'Isso já está rodando: espere terminar.',
    upload_failed: 'A imagem não foi recebida: talvez passe de 20 MB.',
    missing_path: 'Essa pasta ou arquivo não existe mais.',

    // More of the Sysop
    sysop_goal_failed: 'O Sysop não conseguiu receber o objetivo: {detail}',
    bad_code: 'Isso não é um código de autorização: cole o código que a página de autorização mostra.',
    connect_not_waiting: 'Nenhuma conexão espera um código agora: gere um novo link.',
    connect_failed: 'O Sysop não conseguiu iniciar a conexão: {detail}',
    sysop_not_installed: 'O Sysop não está instalado: adicione em Configurações › Sysop.',
    answer_failed: 'A resposta não foi enviada: talvez a pergunta não esteja mais esperando.',
    stop_failed: 'Não havia nada para parar: talvez o Sysop já tenha terminado.',
    session_create_failed: 'Não foi possível criar essa sessão do Sysop.',
    session_update_failed: 'Não foi possível atualizar essa sessão do Sysop.',
    automation_failed: 'Não deu para alterar essa automação: talvez ela já tenha terminado.',
    note_failed: 'Não deu para remover essa nota: talvez ela já não exista.',

    // More of the box, its projects and worktrees
    box_status_failed: 'Não deu para ler o status da box: tente de novo daqui a pouco.',
    bad_box_path: 'Informe o caminho de um checkout do SwarmBox na box.',
    usage_failed: 'Não deu para ler o uso: tente de novo daqui a pouco.',
    orphan_project: 'Essa pasta não é mais uma worktree: remova a pasta.',
    not_an_orphan: 'Essa pasta não é mais uma worktree abandonada: atualize a lista.',
    no_push_job: 'Não há push deste repositório.',
    no_failed_push: 'Não há push recusado para corrigir neste repositório.',

    // More of the local models
    models_status_failed: 'Não deu para ler o status dos modelos locais: tente de novo daqui a pouco.',
    model_add_failed: 'Não deu para adicionar o modelo: {detail}',
    model_unload_failed: 'Não deu para descarregar o modelo: {detail}',
    bad_model_params: 'Essa configuração não foi aceita: {detail}',
    bad_engine_backend: 'Isso não é um backend do motor da box.',
    bad_engine_version: 'Isso não é uma tag de release: use letras, números e . _ -',
    engine_update_failed: 'Não deu para atualizar o motor: {detail}',
    engine_reset_failed: 'Não deu para voltar ao motor fixado: {detail}',

    // A settings file that cannot be read is never replaced (state-file.mjs)
    state_damaged: 'Este arquivo está danificado, por isso não foi alterado: {detail}',
  },
};
