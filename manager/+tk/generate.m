function generate()
%GENERATE toolkit generate: rewrite the generated files of the open project from project.json,
%   as one transaction (tk.write_generated; Phase 3 adds the wrapper, Phase 4 the firmware).
[proj, root, p] = tk.ctx();
tk.validate(p, {}, tk.ports(root, p));
tk.refuse_unsaved(root, p);
tk.txn(root, {'project.json', fullfile('sldd', [p.name '_gen.sldd']), 'wrapper', 'target'}, ...
    @() tk.write_generated(proj, root, p));
fprintf('toolkit generate: %s up to date.\n', p.name);
end
