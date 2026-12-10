function new(varargin)
%NEW toolkit new <folder> [Name n] [Board pico] [Tasks 'fast:0.01, slow:0.1'] [Ref r] [Source s]
%   [Url u] [Commit true]: next_steps.md Phase 1. Everything is checked before the first write;
%   a failure after that deletes what was created (the folder was missing or empty).
o = struct('Name', '', 'Board', 'pico', 'Tasks', 'fast:0.01', 'Ref', '', 'Source', '', ...
           'Url', 'https://github.com/ernsoylu/toolkit.git', 'Commit', false);
[pos, o] = tk.args(varargin, o, 1);

% ---- preconditions (nothing written yet)
tk.host();
root = absolute(pos{1});
existed = isfolder(root);
if isfile(root) || (existed && numel(dir(root)) > 2)
    error('toolkit:folderNotEmpty', '%s exists and is not an empty folder.', root);
end
name = o.Name;
if isempty(name)
    [~, name] = fileparts(root);
    if ~isvarname(name)
        error('toolkit:invalid', ['name: the folder name "%s" is not a valid identifier: pass ' ...
            'Name, e.g. Name %s.'], name, matlab.lang.makeValidName(name));
    end
end
tasks = parse_tasks(o.Tasks);
slow = round(max(cellfun(@(t) t.period, tasks)) * 1000);
p = struct('schema', 1, 'name', name, 'board', o.Board, ...
    'toolkit', struct('url', o.Url, 'ref', '-', 'commit', repmat('0', 1, 40)), ...
    'tasks', {tasks}, 'modules', {{}}, 'interfaces', {{}}, 'assign', struct(), ...
    'connections', {{}}, 'watchdog_ms', min(8388, max(500, 2 * slow)));
tk.validate(p, true);

src = o.Url;
if ~isempty(o.Source), src = absolute(o.Source); end
[s, out] = tk.run({'git', '-c', 'protocol.file.allow=always', 'ls-remote', src});
if s
    error('toolkit:unreachable', 'Cannot reach the toolkit source %s:\n%s', src, strtrim(out));
end
p.toolkit.ref = resolve_ref(o.Ref, out, src);

% ---- create
if ~existed, mkdir(root); end
proj = [];
try
    sub = fullfile(root, 'toolkit');
    tk.run({'git', 'init', '-q', root});
    tk.run({'git', '-C', root, '-c', 'protocol.file.allow=always', 'submodule', 'add', '-q', src, 'toolkit'});
    tk.run({'git', '-C', sub, '-c', 'advice.detachedHead=false', 'checkout', '-q', p.toolkit.ref});
    if ~strcmp(src, o.Url)
        tk.run({'git', '-C', root, 'submodule', 'set-url', 'toolkit', o.Url});
    end
    p.toolkit.commit = strtrim(tk.run({'git', '-C', sub, 'rev-parse', 'HEAD'}));
    tk.run({'git', '-C', root, 'add', 'toolkit', '.gitmodules'});

    proj = matlab.project.createProject('Folder', root, 'Name', name);
    addReference(proj, sub, 'relative');
    t = tk.boards(p.board).target;
    for d = {'sldd', 'wrapper', 'modules', 'tests', fullfile('target', t)}
        mkdir(fullfile(root, d{1}));
        addFile(proj, fullfile(root, d{1}));
        addPath(proj, fullfile(root, d{1}));
    end
    mkdir(fullfile(root, 'work', 'cache'));
    mkdir(fullfile(root, 'work', 'codegen'));
    proj.SimulinkCacheFolder = fullfile(root, 'work', 'cache');
    proj.SimulinkCodeGenFolder = fullfile(root, 'work', 'codegen');

    v = struct('name', name, 'board', p.board, 'tasks', strjoin(cellfun(@(t) ...
        sprintf('%s %g s', t.name, t.period), tasks, 'UniformOutput', false), ', '));
    files = {'.gitignore', 'common/gitignore'; 'README.md', 'common/README.md'; ...
             'buildfile.m', 'common/buildfile.m'; fullfile('tests', 'README.md'), 'common/tests_README.md'; ...
             fullfile('wrapper', '.gitkeep'), 'common/gitkeep'; fullfile('modules', '.gitkeep'), 'common/gitkeep'};
    for k = 1:size(files, 1)
        tk.template(files{k, 2}, fullfile(root, files{k, 1}), v);
    end
    tk.json_write(fullfile(root, 'project.json'), p);
    % <name>_gen.sldd belongs to generate (Phase 2 fills it); it must exist for the reference
    gen = Simulink.data.dictionary.create(fullfile(root, 'sldd', [name '_gen.sldd']));
    saveChanges(gen); close(gen);
    usr = Simulink.data.dictionary.create(fullfile(root, 'sldd', [name '.sldd']));
    addDataSource(usr, 'toolkit.sldd');
    addDataSource(usr, [name '_gen.sldd']);
    saveChanges(usr); close(usr);
    for f = [files(:, 1)' {'project.json', fullfile('sldd', [name '_gen.sldd']), fullfile('sldd', [name '.sldd'])}]
        addFile(proj, fullfile(root, f{1}));
    end
    close(proj);

    % ---- version handoff: the pinned toolkit's generate, in a fresh MATLAB on the new project
    fprintf('toolkit new: running toolkit generate of %s (%s) ...\n', p.toolkit.ref, p.toolkit.commit(1:12));
    m = ['openProject(''' strrep(root, '''', '''''') '''); toolkit generate'];
    [s, out] = tk.run({fullfile(matlabroot, 'bin', 'matlab'), '-batch', m});
    if s
        error('toolkit:generate', 'toolkit generate of the pinned toolkit failed:\n%s', strtrim(out));
    end
    tk.run({'git', '-C', root, 'add', '-A'});
    if o.Commit
        tk.run({'git', '-C', root, 'commit', '-q', '-m', ...
            sprintf('Create project %s (toolkit %s)', name, p.toolkit.ref)});
    end
catch me
    try
        close(proj);                                % open, closed already, or never created
    catch
    end
    rmdir(root, 's');
    if existed, mkdir(root); end
    rethrow(me);
end
openProject(root);
state = 'files staged, not committed';
if o.Commit, state = 'committed'; end
fprintf('toolkit new: project %s in %s (toolkit %s), %s.\n', name, root, p.toolkit.ref, state);
end

function t = parse_tasks(s)
% "fast:0.01, slow:0.1" -> {struct('name','fast','period',0.01), ...}
if ~ischar(s), error('toolkit:usage', 'Tasks: text like "fast:0.01, slow:0.1".'); end
parts = strtrim(strsplit(s, ','));
t = cell(1, numel(parts));
for k = 1:numel(parts)
    nv = strtrim(strsplit(parts{k}, ':'));
    if numel(nv) ~= 2 || isnan(str2double(nv{2}))
        error('toolkit:usage', 'Tasks: "%s" is not name:period (e.g. "fast:0.01, slow:0.1").', parts{k});
    end
    t{k} = struct('name', nv{1}, 'period', str2double(nv{2}));
end
end

function ref = resolve_ref(ref, lsremote, src)
% Default: the newest release tag vX.Y.Z (Q3; no fallback to a branch). An explicit Ref must be
% a tag or branch of the source, or a commit SHA (checked at checkout).
if isempty(ref)
    tags = regexp(lsremote, 'refs/tags/(v\d+\.\d+\.\d+)$', 'tokens', 'lineanchors');
    if isempty(tags)
        error('toolkit:noReleaseTag', 'No release tag (vX.Y.Z) in %s: pass Ref <tag | branch | commit>.', src);
    end
    tags = unique(cellfun(@(c) c{1}, tags, 'UniformOutput', false));
    v = cell2mat(cellfun(@(x) sscanf(x, 'v%d.%d.%d')', tags', 'UniformOutput', false));
    [~, i] = sortrows(v, 'descend');
    ref = tags{i(1)};
elseif isempty(regexp(lsremote, ['refs/(tags|heads)/' regexptranslate('escape', ref) '$'], 'once', 'lineanchors')) ...
        && isempty(regexp(ref, '^[0-9a-f]{7,40}$', 'once'))
    error('toolkit:unknownRef', 'Ref "%s" is not a tag, branch or commit of %s.', ref, src);
end
end

function p = absolute(p)
if ~startsWith(p, '/'), p = fullfile(pwd, p); end
p = char(java.io.File(p).getCanonicalPath());   % resolves . / .. and symlinks; p may not exist
end
