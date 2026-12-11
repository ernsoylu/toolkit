function [w, steps] = generate()
%GENERATE toolkit generate: rewrite the generated files of the open project from project.json as
%   one transaction (tk.write_generated), check every module's compiled rate and the wrapper's
%   task -> step<i> mapping (tk.rates), then print the wiring table. Returns the wiring
%   (tk.wiring) and the step index of each task (NaN: no module).
[proj, root, p] = tk.ctx();
ports = tk.ports(root, p);
tk.validate(p, {}, ports);
tk.wiring(p, ports);
tk.refuse_unsaved(root, p);
w = [];
steps = [];
    function step()
        w = tk.write_generated(root, p);
        steps = tk.rates(root, p);
    end
tk.txn(root, {'project.json', fullfile('sldd', [p.name '_gen.sldd']), 'wrapper', 'target'}, @step);
tk.register_generated(proj, root, p);
fprintf('toolkit generate: %s up to date.\n', p.name);
for k = 1:numel(p.tasks)
    t = p.tasks{k};
    s = '(no module: no step function)';
    if ~isnan(steps(k)), s = sprintf('%s_wrapper_step%d', p.name, steps(k)); end
    fprintf('  task %-12s %8g s  %s\n', t.name, t.period, s);
end
for x = w.edges
    rt = '';
    if x.rt, rt = '  (Rate Transition)'; end
    dims = '';
    if ~strcmp(x.dims, '1'), dims = ['[' x.dims ']']; end
    fprintf('  %-28s -> %-28s %s%s%s\n', x.src, x.dst, x.type, dims, rt);
end
for k = 1:numel(w.warnings), fprintf('  note: %s\n', w.warnings{k}); end
end
