function save(proj, root, p, newNames, extraPaths, extraFn, registerFn)
%SAVE Apply a changed project as one transaction (docs/manager_design.md "Transactions"): validate p,
%   refuse unsaved project files, snapshot, write project.json, run extraFn (e.g. create a module
%   model), regenerate; restore everything on any error. registerFn (project files / path) runs
%   only after success: the project definition is not part of the snapshot.
if nargin < 5, extraPaths = {}; end
if nargin < 6, extraFn = []; end
if nargin < 7, registerFn = []; end
skip = {};
if iscell(newNames), skip = newNames; end
ports = tk.ports(root, p, skip);
tk.validate(p, newNames, ports);
tk.wiring(p, ports);                                % cycles, C symbols: before writing
tk.refuse_unsaved(root, p);
paths = [{'project.json', fullfile('sldd', [p.name '_gen.sldd']), 'wrapper', 'target'}, extraPaths];
    function step()
        tk.json_write(fullfile(root, 'project.json'), p);
        tk.fail_point('project.json');
        if ~isempty(extraFn), extraFn(); end
        tk.write_generated(root, p);
    end
tk.txn(root, paths, @step);
tk.register_generated(proj, root, p);
if ~isempty(registerFn), registerFn(); end
end
