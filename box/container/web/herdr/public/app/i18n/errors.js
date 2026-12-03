// The Web Studio's words of the `errors` namespace: t('errors.<key>'). Every locale has the same keys, placeholders and plural forms
// (tests/fast/test_ui_i18n.py); en-US is the fallback of a missing key.
//
// The keys are the `error` codes a failed call returns (errorText(d, fallback) in i18n.js). Only codes a person can see are here;
// a code whose server message carries the detail that matters (git_error, timeout, missing_path...) is left out, so its message shows.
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
    unknown_model: 'That model is not in the catalogue.',
    model_in_use: 'That model is the one of the settings: choose another before deleting it.',
    job_cancelled: 'Cancelled: nothing was changed.',
    job_not_cancellable: 'That action is not running, or cannot be cancelled.',
    models_not_installed: 'The local-models addon is not installed.',
    bad_model_ref: 'Give the address of one .gguf file of Hugging Face.',
    bad_model_name: 'A name is lower case letters, digits and . _ -, at most 41.',
    job_lost: 'The Web Studio restarted during the action: open Settings again to see how it ended.',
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
    bad_base: 'A branch base não foi encontrado.',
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
    unknown_model: 'Esse modelo não está no catálogo.',
    model_in_use: 'Esse é o modelo das configurações: escolha outro antes de apagá-lo.',
    job_cancelled: 'Cancelado: nada foi alterado.',
    job_not_cancellable: 'Essa ação não está rodando, ou não pode ser cancelada.',
    models_not_installed: 'O addon local-models não está instalado.',
    bad_model_ref: 'Informe o endereço de um arquivo .gguf do Hugging Face.',
    bad_model_name: 'Um nome tem letras minúsculas, dígitos e . _ -, até 41.',
    job_lost: 'O Web Studio reiniciou durante a ação: abra Configurações de novo para ver como terminou.',
  },
};
