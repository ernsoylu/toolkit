function build(varargin)
%BUILD toolkit build [NoFirmware true] [AllowUnwired true] (docs/manager_design.md Phase 4)
%   Firmware-level preconditions -> delete the manifest -> generate -> build-level validation ->
%   target code of the wrapper (ProjectERT) -> packNGo into work/codegen_src -> CMake + make in
%   work/fw/build -> work/fw/<name>.uf2 + <name>.manifest.json (written last, only on success).
%   NoFirmware true stops after packNGo (Model level: a code-generation check, no manifest).
%   AllowUnwired true accepts open module inputs, undriven outputs and unread inputs.
[~, o] = tk.args(varargin, struct('NoFirmware', false, 'AllowUnwired', false), 0);
[~, root, p] = tk.ctx();
tg = tk.boards(p.board).target;
if ~strcmp(tg, 'rp2040')
    error('toolkit:notImplemented', '%s target: not implemented yet, models and wrapper are ready.', upper(tg));
end
if ~o.NoFirmware, [tools, loc] = tk.fw_tools(root); end
fw = fullfile(root, 'work', 'fw');
if ~isfolder(fw), mkdir(fw); end
man = fullfile(fw, [p.name '.manifest.json']);
if isfile(man), delete(man); end                  % a failed build leaves no image that looks current
for k = 1:numel(p.modules)
    m = p.modules{k}.name;
    if bdIsLoaded(m) && strcmp(get_param(m, 'Dirty'), 'on')
        error('toolkit:unsaved', '%s has unsaved changes: save or close it first.', m);
    end
end

w = tk.generate();
bad = w.warnings(~(o.AllowUnwired & w.unwired));
a = tk.assignments(p, p.board);
for i = 1:numel(p.interfaces)
    n = p.interfaces{i}.name;
    if ~any(strcmp({a.name}, n))
        bad{end+1} = sprintf('interface %s has no pin on board %s (toolkit io assign %s <pin>)', n, p.board, n); %#ok<AGROW>
    end
end
if ~isempty(bad)
    error('toolkit:build', 'toolkit build: the project is not complete (AllowUnwired true accepts open ends):\n  %s', ...
        strjoin(bad, sprintf('\n  ')));
end

target_code(root, p);
src = fullfile(root, 'work', 'codegen_src');
if o.NoFirmware
    d = dir(fullfile(src, '*.c'));
    fprintf('toolkit build: target code of %s in work/codegen_src (%d C files); no firmware (NoFirmware true).\n', ...
        p.name, numel(d));
    return
end

% ---- firmware
h = tk.input_hash(root, p, tools);
[st, c] = tk.run({'git', '-C', root, 'rev-parse', 'HEAD'});
commit = 'none';
if st == 0, commit = strtrim(c); end
dirty = strtrim(tk.run({'git', '-C', root, 'status', '--porcelain'})) ~= "";
id = h(1:12);
if dirty, id = [id '-dirty']; end
bd = fullfile(fw, 'build');
logf = fullfile(fw, 'build.log');
step(logf, 'w', {'cmake', '-S', fullfile(root, 'target', 'rp2040'), '-B', bd, '-G', 'Unix Makefiles', ...
    ['-DPICO_SDK_PATH=' loc.Sdk], ['-DPICO_TOOLCHAIN_PATH=' fileparts(loc.GccBin)], ...
    ['-DFREERTOS_KERNEL_PATH=' loc.FreeRTOS], ['-DPICOTOOL_FETCH_FROM_GIT_PATH=' loc.PicotoolCache], ...
    ['-DTK_BUILD_ID=' id]}, 'CMake configure');
step(logf, 'a', {'make', '-C', bd, sprintf('-j%d', feature('numcores'))}, 'Firmware build');
tk.fail_point('link');
uf2 = fullfile(fw, [p.name '.uf2']);
copyfile(fullfile(bd, [p.name '.uf2']), uf2);
copyfile(fullfile(bd, [p.name '.elf']), fullfile(fw, [p.name '.elf']));
sz = textscan(tk.run({fullfile(loc.GccBin, 'arm-none-eabi-size'), fullfile(fw, [p.name '.elf'])}), ...
    '%f %f %f %*[^\n]', 'HeaderLines', 1);
m = struct('name', p.name, 'board', p.board, 'build_id', id, 'uf2', ['work/fw/' p.name '.uf2'], ...
    'uf2_sha256', tk.sha256(tk.read_bytes(uf2)), 'input_hash', h, 'project_commit', commit, ...
    'project_dirty', dirty, 'tools', tools, 'built', char(datetime('now', 'Format', 'yyyy-MM-dd''T''HH:mm:ss')));
tk.write_text(man, jsonencode(m, 'PrettyPrint', true));
fprintf(['toolkit build: %s, build id %s\n  %s\n  flash %d bytes, RAM %d bytes (data + bss) of 264 KB\n' ...
    '  next: toolkit flash\n'], p.name, id, uf2, sz{1} + sz{2}, sz{2} + sz{3});
end

function target_code(root, p)
% ProjectERT stands in for ProjectERT_SIL in memory (every model resolves its ConfigSetRef from
% <name>_gen.sldd: wrapper and modules get the same target settings, no model is changed), in
% work/codegen_fw/<board> / cache_fw/<board> (no shared _sharedutils with SIL, nor between boards:
% the Hardware board is part of the configuration); packNGo -> work/codegen_src
% ponytail: keyed by board name only; a board whose chip device changes (toolkit update) keeps a
% stale folder: delete work/codegen_fw/<board> and work/cache_fw/<board> by hand.
wr = [p.name '_wrapper'];
models = [cellfun(@(m) m.name, p.modules, 'UniformOutput', false), {wr}];
close_models(models);                               % reloaded below, resolving the swapped config
dd = Simulink.data.dictionary.open(fullfile(root, 'sldd', [p.name '_gen.sldd']));
cs = getSection(dd, 'Configurations');
tgt = getValue(getEntry(cs, 'ProjectERT'));
tgt.Name = 'ProjectERT_SIL';
setValue(getEntry(cs, 'ProjectERT_SIL'), tgt);
g0 = Simulink.fileGenControl('getConfig');
undo = onCleanup(@() restore(models, dd, g0));
cg = fullfile(root, 'work', 'codegen_fw', p.board);
Simulink.fileGenControl('set', 'CacheFolder', fullfile(root, 'work', 'cache_fw', p.board), ...
    'CodeGenFolder', cg, 'createDir', true);
evalc('slbuild(wr)');
bi = load(fullfile(cg, [wr '_ert_rtw'], 'buildInfo.mat'));
f = bi.buildInfo.Src.Files;
bi.buildInfo.Src.Files = f(~strcmp({f.FileName}, 'rt_main.c'));   % ERT's static main (group Legacy): ours replaces it
zf = fullfile(root, 'work', 'fw', [wr '_src.zip']);
packNGo(bi.buildInfo, 'packType', 'flat', 'fileName', zf, 'minimalHeaders', true);
src = fullfile(root, 'work', 'codegen_src');
if isfolder(src), rmdir(src, 's'); end             % no stale sources of removed modules
unzip(zf, src);
end

function restore(models, dd, g0)
close_models(models);
discardChanges(dd);
Simulink.fileGenControl('setConfig', 'config', g0);
end

function close_models(models)
for k = 1:numel(models)
    if bdIsLoaded(models{k}), close_system(models{k}, 0); end
end
end

function step(logf, mode, argv, what)
[st, out] = tk.run(argv);
fid = fopen(logf, mode);
fprintf(fid, '$ %s\n%s\n', strjoin(argv, ' '), out);
fclose(fid);
if st ~= 0
    t = splitlines(strtrim(out));
    error('toolkit:build', '%s failed (log: %s):\n%s', what, logf, strjoin(t(max(1, end-15):end), newline));
end
end
