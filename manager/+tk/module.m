function module(sub, varargin)
%MODULE toolkit module add <mod> Task <task> [In 'a:Type, b:Type[3]'] [Out 'c:Type']
%       toolkit module remove <mod> [Cascade true]
%   add: records the module, creates modules/<mod>/<mod>.slx once (In / Out are creation
%   arguments only: the model owns its ports afterwards). remove: drops it from project.json
%   (the model folder stays); refuses while connections use it, unless Cascade true.
[proj, root, p] = tk.ctx();
switch lower(char(sub))
    case 'add'
        [pos, o] = tk.args(varargin, struct('Task', '', 'In', '', 'Out', ''), 1);
        mod = pos{1};
        if isempty(o.Task), error('toolkit:usage', 'module add: Task <task> is required.'); end
        tk.check_name(mod, 'module', true);
        if isfolder(fullfile(root, 'modules', mod))
            error('toolkit:invalid', 'module: modules/%s exists already (a module model is created once).', mod);
        end
        sec = getSection(Simulink.data.dictionary.open(fullfile(root, 'sldd', [p.name '.sldd'])), 'Design Data');
        ins = parse_ports(o.In, 'In', sec);
        outs = parse_ports(o.Out, 'Out', sec);
        n = [{ins.name} {outs.name}];
        if numel(unique(n)) < numel(n)
            error('toolkit:invalid', 'module %s: port names must be unique within the module.', mod);
        end
        p.modules{end+1} = struct('name', mod, 'task', o.Task);
        d = fullfile(root, 'modules', mod);
        tk.save(proj, root, p, {mod}, {fullfile('modules', mod)}, ...
            @() tk.make_module(root, p, mod, ins, outs), @() register(proj, d));
        fprintf('toolkit module add: %s (task %s), model modules/%s/%s.slx\n', mod, o.Task, mod, mod);
    case 'remove'
        [pos, o] = tk.args(varargin, struct('Cascade', false), 1);
        mod = pos{1};
        i = find(cellfun(@(m) strcmp(m.name, mod), p.modules), 1);
        if isempty(i), error('toolkit:invalid', 'module: no module "%s".', mod); end
        p.connections = tk.drop_connections(p.connections, @(e) startsWith(e, [mod '.']), ...
            sprintf('module %s', mod), o.Cascade);
        p.modules(i) = [];
        tk.save(proj, root, p, {});
        fprintf('toolkit module remove: %s (modules/%s kept)\n', mod, mod);
    otherwise
        error('toolkit:usage', 'module: add or remove.');
end
end

function register(proj, d)
addFolderIncludingChildFiles(proj, d);
addPath(proj, d);
end

function s = parse_ports(txt, field, sec)
% 'a:Type, b:Type[3]' -> struct array (name, type, dims)
s = struct('name', {}, 'type', {}, 'dims', {});
if isempty(strtrim(txt)), return; end
for part = strtrim(strsplit(txt, ','))
    t = regexp(part{1}, '^(\w+)\s*:\s*(\w+)\s*(\[\d+\])?$', 'tokens', 'once');   % a group nested in (?:..)? is never returned
    if isempty(t)
        error('toolkit:usage', '%s: "%s" is not name:Type or name:Type[n].', field, part{1});
    end
    tk.check_name(t{1}, sprintf('%s %s', field, t{1}), false);
    if numel(t) < 3 || isempty(t{3}), t{3} = '[1]'; end   % an unmatched optional group is dropped
    s(end+1) = struct('name', t{1}, 'type', tk.port_type(t{2}, sec, sprintf('%s %s', field, t{1})), ...
        'dims', t{3}(2:end-1)); %#ok<AGROW>
end
end
