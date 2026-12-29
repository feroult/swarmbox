// The box in one look (`swarmbox status`): the folders with work in them, who works in each, and the worktrees nobody is in. A program puts it together
// from what the core tells it.
export default (box) => {
  const ask = async (section, stdin) => { const { available, ...o } = await box.state('swarmbox-state', ['--section', section], 'overview_failed', { stdin }); return o; };
  return {
    read: async () => ask('workspace', JSON.stringify({ tabs: (await box.tabs.now()).tabs, sessions: box.people.sessions(), worktrees: await box.worktrees.list().catch(() => []) })),
    views: { system: () => ask('system', '') },
    actions: {},
  };
};
