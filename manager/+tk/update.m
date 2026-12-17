function update(varargin)
%UPDATE toolkit update [Ref r] [Source s] [NoFirmware true] (docs/manager_design.md Phase 6)
%   Move the toolkit submodule to Ref (default: the newest release tag of Source, default the
%   project's toolkit URL), then check the project with the new toolkit in a fresh MATLAB:
%   `toolkit build` (generate, target code, firmware when the Firmware level is available;
%   NoFirmware true skips the firmware). On success the change is staged (submodule,
%   project.json, generated files); on any failure the project is put back exactly as it was.
%   Refused while the project or the submodule has uncommitted changes: the rollback is git's.
%
%   Version handoff: once the submodule has moved, every other toolkit file on disk is the new
%   one (MATLAB reloads changed files on their next call; the executing file keeps its code). So
%   after the move this file calls only builtins and its own subfunctions.
[~, o] = tk.args(varargin, struct('Ref', '', 'Source', '', 'NoFirmware', false), 0);
[proj, root, p] = tk.ctx();
sub = fullfile(root, 'toolkit');

% ---- preconditions (old toolkit code; nothing changed yet)
s = strtrim(tk.run({'git', '-C', sub, 'status', '--porcelain'}));
if ~isempty(s)
    error('toolkit:dirty', 'The toolkit submodule has uncommitted changes; commit or remove them first:\n%s', s);
end
s = strtrim(tk.run({'git', '-C', root, 'status', '--porcelain'}));
if ~isempty(s)
    error('toolkit:dirty', ['The project has uncommitted changes; commit them first (an update ' ...
        'that fails is undone with git):\n%s'], s);
end
tk.refuse_unsaved(root, p);
for m = find_system('type', 'block_diagram')'
    if startsWith(get_param(m{1}, 'FileName'), [root filesep]) && strcmp(get_param(m{1}, 'Dirty'), 'on')
        error('toolkit:unsaved', '%s has unsaved changes: save or close it first.', m{1});
    end
end
old = strtrim(tk.run({'git', '-C', sub, 'rev-parse', 'HEAD'}));
src = p.toolkit.url;
if ~isempty(o.Source), src = o.Source; end
[st, out] = tk.run({'git', '-c', 'protocol.file.allow=always', 'ls-remote', src});
if st
    error('toolkit:unreachable', 'Cannot reach the toolkit source %s:\n%s', src, strtrim(out));
end
ref = tk.resolve_ref(o.Ref, out, src);
tk.run({'git', '-C', sub, '-c', 'protocol.file.allow=always', 'fetch', '-q', src, ...
    '+refs/tags/*:refs/tags/*', '+refs/heads/*:refs/remotes/tk_update/*'});
new = '';
for c = {ref, ['refs/remotes/tk_update/' ref]}
    [st, out] = tk.run({'git', '-C', sub, 'rev-parse', '-q', '--verify', [c{1} '^{commit}']});
    if ~st, new = strtrim(out); break; end
end
if isempty(new), error('toolkit:unknownRef', 'Ref "%s" is not a tag, branch or commit of %s.', ref, src); end
if strcmp(new, old)
    fprintf('toolkit update: %s already uses %s (%s).\n', p.name, ref, new(1:12));
    return
end
fprintf('toolkit update: %s -> %s (%s) ...\n', p.toolkit.ref, ref, new(1:12));

% ---- the check that runs in the new toolkit (public commands only)
chk = fullfile(root, 'work', 'update', 'tk_update_check.m');
if ~isfolder(fileparts(chk)), mkdir(fileparts(chk)); end
tk.write_text(chk, check_script(root, o.NoFirmware));

% ---- move: from here on, builtins and subfunctions only (see help)
p.toolkit.ref = ref;
p.toolkit.commit = new;
try
    tk.json_write(fullfile(root, 'project.json'), p);
    close_all(root);
    close(proj);                                    % takes the toolkit off the path
    sh({'git', '-C', sub, '-c', 'advice.detachedHead=false', 'checkout', '-q', new});
    for d = [dir(fullfile(root, 'work', 'codegen*')); dir(fullfile(root, 'work', 'cache*'))]'
        if d.isdir, clear_contents(fullfile(d.folder, d.name)); end   % stale _sharedutils
    end
    [st, out] = sh({fullfile(matlabroot, 'bin', 'matlab'), '-batch', sprintf('run(%s)', lit(chk))});
    if st
        e = regexp(out, 'TK_UPDATE_ERROR ([^\n]*)', 'tokens', 'once');
        if isempty(e), e = {tail(out)}; end
        error('toolkit:update', 'the project does not build with toolkit %s: %s', ref, e{1});
    end
    res = regexp(out, 'TK_UPDATE_RESULT ([^\n]*)', 'tokens', 'once');
catch me
    sh({'git', '-C', root, 'reset', '-q', '--hard', 'HEAD'});
    sh({'git', '-C', root, 'clean', '-q', '-f', '-d'});            % files it created (not ignored ones)
    sh({'git', '-C', sub, '-c', 'advice.detachedHead=false', 'checkout', '-q', old});
    openProject(root);
    error('toolkit:update', 'toolkit update failed, the project is back on %s (%s): %s', ...
        strtrim(sh({'git', '-C', sub, 'describe', '--tags', '--always'})), old(1:12), me.message);
end
sh({'git', '-C', root, 'add', '-A'});
openProject(root);
fprintf('toolkit update: %s now uses toolkit %s (%s); %s. Changes staged, not committed.\n', ...
    root, ref, new(1:12), res{1});
end

function t = check_script(root, noFw)
% the build check in the new toolkit: firmware when its tools are there (and not NoFirmware), else
% target code; an incomplete project (open ends, interfaces without pins) is checked up to generate
t = sprintf([ ...
    'openProject(%s);\n' ...
    'r = ''firmware built'';\n' ...
    'try\n' ...
    'try\n' ...
    '    if %d, error(''toolkit:missingTool'', ''NoFirmware true''); end\n' ...
    '    toolkit build AllowUnwired true\n' ...
    'catch e\n' ...
    '    if strcmp(e.identifier, ''toolkit:missingTool'')\n' ...
    '        r = [''target code generated, firmware not checked ('' strtok(e.message, newline) '')''];\n' ...
    '        try\n' ...
    '            toolkit build NoFirmware true AllowUnwired true\n' ...
    '        catch e\n' ...
    '            if ~strcmp(e.identifier, ''toolkit:build''), rethrow(e); end\n' ...
    '            r = ''generated, target code not checked (project incomplete)'';\n' ...
    '        end\n' ...
    '    elseif strcmp(e.identifier, ''toolkit:build'')\n' ...
    '        r = ''generated, target code not checked (project incomplete)'';\n' ...
    '    else\n' ...
    '        rethrow(e);\n' ...
    '    end\n' ...
    'end\n' ...
    'catch e\n' ...                               % the message on one line for the report
    '    fprintf(''TK_UPDATE_ERROR %%s\\n'', strjoin(splitlines(strtrim(e.message)), '' | ''));\n' ...
    '    rethrow(e);\n' ...
    'end\n' ...
    'fprintf(''TK_UPDATE_RESULT %%s\\n'', r);\n'], lit(root), noFw);
end

function close_all(root)
% models and dictionaries of the project (none has unsaved changes: checked before)
for m = find_system('type', 'block_diagram')'
    if startsWith(get_param(m{1}, 'FileName'), [root filesep]), close_system(m{1}, 0); end
end
for pass = 1:3                                      % referencing dictionaries first
    open = Simulink.data.dictionary.getOpenDictionaryPaths();
    for f = open(startsWith(open, [root filesep]))'
        [~, n, e] = fileparts(f{1});
        try
            Simulink.data.dictionary.closeAll([n e], '-discard');
        catch                                       % still referenced: next pass
        end
    end
end
end

function clear_contents(d)
for x = dir(d)'
    if any(strcmp(x.name, {'.', '..'})), continue; end
    f = fullfile(d, x.name);
    if x.isdir, rmdir(f, 's'); else, delete(f); end
end
end

function varargout = sh(argv)
% tk.run, kept here for the version handoff
q = cellfun(@(a) ['''' strrep(char(a), '''', '''\''''') ''''], argv, 'UniformOutput', false);
[status, out] = system(['/usr/bin/env -u LD_LIBRARY_PATH PAGER=cat GIT_PAGER=cat GIT_TERMINAL_PROMPT=0 ' ...
    strjoin(q, ' ') ' < /dev/null 2>&1']);
if nargout < 2
    if status ~= 0
        error('toolkit:command', '%s failed (exit %d):\n%s', strjoin(cellstr(argv), ' '), status, strtrim(out));
    end
    varargout = {out};
else
    varargout = {status, out};
end
end

function s = lit(t)
s = ['''' strrep(t, '''', '''''') ''''];
end

function t = tail(out)
l = splitlines(strtrim(out));
t = strjoin(l(max(1, end - 15):end), newline);
end
