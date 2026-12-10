function tests = toolkit_manager_test
%TOOLKIT_MANAGER_TEST Project manager (manager/, next_steps.md): runtests('tests/toolkit_manager_test.m')
%   - pure logic in this process, no Simulink: JSON round trip, validation, names, argument
%     parser, shell quoting, transaction rollback
%   - toolkit new: rejections (all before the first write) in this process; the full scenario in
%     separate `matlab -batch` processes on a fixture repo (a temporary git repo made from the
%     working tree, tag v0.0.0), so the open toolkit project is never touched
tests = functiontests(localfunctions);
end

% ------------------------------------------------------------------ JSON
function testJsonRoundTrip(tc)
a = struct('name', 'fast', 'period', 0.01);
b = struct('name', 'slow', 'period', 0.1);
c = struct('producer', 'io.x', 'consumer', 'm.x');
f = [tempname '.json'];
cleanup = onCleanup(@() delete(f));
for lst = {{}, {a}, {a, b}, {a, c}}                % 0, 1, 2 same-key, 2 mixed-key elements
    p = struct('schema', 1, 'tasks', lst(1), 'assign', struct());
    tk.json_write(f, p);
    q = tk.json_read(f);
    tc.verifyEqual(q, p, sprintf('%d element(s)', numel(lst{1})));
    tc.verifyTrue(startsWith(strtrim(regexp(fileread(f), '"tasks": *(\S)', 'tokens', 'once')), '['), ...
        'a list is always written as a JSON array');
end
end

% ------------------------------------------------------------------ validation
function testValidateGood(tc)
p = good_project();
tk.validate(p);
p.tasks{end+1} = struct('name', 'slow', 'period', 0.1);
tk.validate(p);
tc.verifyTrue(true);
end

function testValidateRejects(tc)
cases = {
    'tasks',       @(p) setfield(p, 'tasks', {}),                                  'at least one'
    'harmonic',    @(p) add_task(p, 'slow', 0.025),                                'harmonic'
    'sorted',      @(p) add_task(p, 'slow', 0.005),                                'sorted fastest first'
    'whole ms',    @(p) add_task(p, 'slow', 0.0205),                               'whole number of ms'
    'too long',    @(p) add_task(p, 'slow', 70),                                   'whole number of ms'
    'dup task',    @(p) add_task(p, 'fast', 0.1),                                  'already used'
    'task=name',   @(p) add_task(p, 'heater', 0.1),                                'already used'
    'unknown key', @(p) setfield(p, 'colour', 'red'),                              'colour: unknown field'
    'task key',    @(p) setfield(p, 'tasks', {struct('name','fast','period',0.01,'prio',1)}), 'tasks{1}.prio: unknown field'
    'missing',     @(p) rmfield(p, 'board'),                                       'board: missing'
    'board',       @(p) setfield(p, 'board', 'uno'),                               'unknown board "uno"'
    'C keyword',   @(p) setfield(p, 'name', 'static'),                             'C keyword'
    'MAB name',    @(p) setfield(p, 'name', 'Reset'),                              'MAB'
    'io',          @(p) setfield(p, 'name', 'io'),                                 'reserved'
    'identifier',  @(p) setfield(p, 'name', 'my-heater'),                          'valid MATLAB identifier'
    'keyword',     @(p) setfield(p, 'name', 'end'),                                'valid MATLAB identifier'
    'commit',      @(p) setfield(p, 'toolkit', setfield(p.toolkit, 'commit', 'abc')), '40-character'
    'watchdog lo', @(p) setfield(p, 'watchdog_ms', 10),                            'watchdog_ms'
    'watchdog hi', @(p) setfield(p, 'watchdog_ms', 9000),                          'watchdog_ms'
    'list',        @(p) setfield(p, 'modules', 3),                                 'modules: must be a list'
    };
for k = 1:size(cases, 1)
    p = cases{k, 2}(good_project());
    tc.verifyError(@() tk.validate(p), 'toolkit:invalid', cases{k, 1});
    try
        tk.validate(p);
    catch me
        tc.verifySubstring(me.message, cases{k, 3}, cases{k, 1});
    end
end
tc.verifyError(@() tk.validate(setfield(good_project(), 'schema', 2)), 'toolkit:newerSchema');
% a new name must not exist on the path (a toolkit function / model)
tc.verifyError(@() tk.validate(setfield(good_project(), 'name', 'pil_target'), true), 'toolkit:invalid');
tk.validate(setfield(good_project(), 'name', 'pil_target'));     % existing project: allowed
end

function p = good_project()
p = struct('schema', 1, 'name', 'heater', 'board', 'pico', ...
    'toolkit', struct('url', 'https://github.com/ernsoylu/toolkit.git', 'ref', 'v0.1.0', 'commit', repmat('a', 1, 40)), ...
    'tasks', {{struct('name', 'fast', 'period', 0.01)}}, 'modules', {{}}, 'interfaces', {{}}, ...
    'assign', struct(), 'connections', {{}}, 'watchdog_ms', 500);
end

function p = add_task(p, name, period)
p.tasks{end+1} = struct('name', name, 'period', period);
end

% ------------------------------------------------------------------ arguments, shell quoting
function testArgs(tc)
d = struct('Freq', [], 'Yes', false, 'Path', '', 'Name', 'x');
[pos, o] = tk.args({"add", 'freq', '"0x10"', 'YES', 'true', 'path', '~/a b'}, d, 1);
tc.verifyEqual(pos, {'add'});
tc.verifyEqual(o.Freq, 16);
tc.verifyEqual(o.Yes, true);
tc.verifyEqual(o.Path, [getenv('HOME') '/a b']);
tc.verifyEqual(o.Name, 'x');
[~, o] = tk.args({'Freq', 1000, 'Yes', '0'}, d, 0);              % function syntax: typed values
tc.verifyEqual([o.Freq double(o.Yes)], [1000 0]);
tc.verifyError(@() tk.args({'Colour', 'red'}, d, 0), 'toolkit:usage');
tc.verifyError(@() tk.args({'Freq'}, d, 0), 'toolkit:usage');
tc.verifyError(@() tk.args({'Freq', 'fast'}, d, 0), 'toolkit:usage');
tc.verifyError(@() tk.args({}, d, 1), 'toolkit:usage');
end

function testRunQuoting(tc)
arg = 'a b''c $HOME `x` "q"; ls';
tc.verifyEqual(tk.run({'printf', '%s', arg}), arg);
[s, ~] = tk.run({'false'});
tc.verifyNotEqual(s, 0);
tc.verifyError(@() tk.run({'false'}), 'toolkit:command');
end

% ------------------------------------------------------------------ transaction
function testTxnRollback(tc)
r = tempname;
mkdir(fullfile(r, 'target', 'rp2040'));
cleanup = onCleanup(@() rmdir(r, 's'));
tk.write_text(fullfile(r, 'project.json'), 'old');
tk.write_text(fullfile(r, 'target', 'rp2040', 'keep.c'), 'keep');
tk.write_text(fullfile(r, 'target', 'rp2040', 'gone.c'), 'gone');
    function change()
        tk.write_text(fullfile(r, 'project.json'), 'new');
        tk.write_text(fullfile(r, 'target', 'rp2040', 'keep.c'), 'changed');
        delete(fullfile(r, 'target', 'rp2040', 'gone.c'));
        tk.write_text(fullfile(r, 'target', 'rp2040', 'added.c'), 'added');
        mkdir(fullfile(r, 'wrapper'));
        tk.write_text(fullfile(r, 'wrapper', 'w.slx'), 'w');
        error('test:fail', 'injected');
    end
tc.verifyError(@() tk.txn(r, {'project.json', 'wrapper', 'target'}, @change), 'test:fail');
tc.verifyEqual(fileread(fullfile(r, 'project.json')), 'old');
tc.verifyEqual(fileread(fullfile(r, 'target', 'rp2040', 'keep.c')), 'keep');
tc.verifyEqual(fileread(fullfile(r, 'target', 'rp2040', 'gone.c')), 'gone');
tc.verifyFalse(isfile(fullfile(r, 'target', 'rp2040', 'added.c')));
tc.verifyFalse(isfolder(fullfile(r, 'wrapper')));
tc.verifyFalse(isfolder(fullfile(r, 'work', 'txn')));
tk.txn(r, {'project.json'}, @() tk.write_text(fullfile(r, 'project.json'), 'committed'));
tc.verifyEqual(fileread(fullfile(r, 'project.json')), 'committed');
end

% ------------------------------------------------------------------ toolkit new: rejections
function testNewRejects(tc)
r = tempname;
mkdir(r);
cleanup = onCleanup(@() rmdir(r, 's'));
ne = fullfile(r, 'full');
mkdir(ne);
tk.write_text(fullfile(ne, 'x'), 'x');
tc.verifyError(@() toolkit('new', ne), 'toolkit:folderNotEmpty');
tc.verifyError(@() toolkit('new', fullfile(r, 'my-heater')), 'toolkit:invalid');
tc.verifyError(@() toolkit('new', fullfile(r, 'heater'), 'Board', 'uno'), 'toolkit:invalid');
tc.verifyError(@() toolkit('new', fullfile(r, 'heater'), 'Tasks', 'fast:0.01, slow:0.025'), 'toolkit:invalid');
tc.verifyError(@() toolkit('new', fullfile(r, 'heater'), 'Tasks', 'fast'), 'toolkit:usage');
% a source with commits but no release tag
src = fullfile(r, 'notag');
tk.run({'git', 'init', '-q', src});
tk.run({'git', '-C', src, '-c', 'user.name=fixture', '-c', 'user.email=fixture@example.invalid', ...
    'commit', '-q', '--allow-empty', '-m', 'x'});
tk.run({'git', '-C', src, 'tag', 'v1.0'});                       % not vX.Y.Z
tc.verifyError(@() toolkit('new', fullfile(r, 'heater'), 'Source', src), 'toolkit:noReleaseTag');
tc.verifyError(@() toolkit('new', fullfile(r, 'heater'), 'Source', src, 'Ref', 'v9.9.9'), 'toolkit:unknownRef');
tc.verifyError(@() toolkit('new', fullfile(r, 'heater'), 'Source', fullfile(r, 'none')), 'toolkit:unreachable');
% git missing from the PATH
path0 = getenv('PATH');
restore = onCleanup(@() setenv('PATH', path0));
setenv('PATH', r);
tc.verifyError(@() toolkit('new', fullfile(r, 'heater')), 'toolkit:missingTool');
setenv('PATH', path0);
tc.verifyEqual(sort({dir(r).name}), sort({'.', '..', 'full', 'notag'}), 'nothing written');
end

% ------------------------------------------------------------------ toolkit new: scenario
function testNewScenario(tc)
r = tempname;
mkdir(r);
cleanup = onCleanup(@() rmdir(r, 's'));
fx = fullfile(r, 'fixture');
sha = make_fixture(fx);
dst = fullfile(r, 'my projects', 'heater');                      % a space in the path
mkdir(fileparts(dst));
mb = fullfile(matlabroot, 'bin', 'matlab');

% from the fixture's manager (not on the path of the project being created), default Ref
m = ['addpath(' q(fullfile(fx, 'manager')) '); toolkit new ' q(dst) ...
     ' Tasks ''fast:0.01, slow:0.05'' Source ' q(fx)];
[s, out] = tk.run({mb, '-batch', m});
tc.assertEqual(s, 0, out);

p = tk.json_read(fullfile(dst, 'project.json'));
tc.verifyEqual(p.name, 'heater');
tc.verifyEqual(p.toolkit.ref, 'v0.0.0');
tc.verifyEqual(p.toolkit.commit, sha);
tc.verifyEqual(cellfun(@(t) t.period, p.tasks), [0.01 0.05]);
tc.verifySubstring(fileread(fullfile(dst, '.gitmodules')), 'url = https://github.com/ernsoylu/toolkit.git');
readme = fileread(fullfile(dst, 'target', 'rp2040', 'README.md'));
tc.verifySubstring(readme, 'GENERATED by toolkit generate - do not edit (toolkit v0.0.0');
for f = {'heater.prj', 'README.md', 'buildfile.m', '.gitignore', 'sldd/heater.sldd', 'sldd/heater_gen.sldd'}
    tc.verifyTrue(isfile(fullfile(dst, f{1})), f{1});
end
[s, ~] = tk.run({'git', '-C', dst, 'rev-parse', '--verify', '-q', 'HEAD'});
tc.verifyNotEqual(s, 0, 'no commit without Commit true');
staged = tk.run({'git', '-C', dst, 'diff', '--cached', '--name-only'});
for f = {'project.json', 'toolkit', '.gitmodules', 'target/rp2040/README.md', 'sldd/heater.sldd'}
    tc.verifyTrue(any(strcmp(splitlines(staged), f{1})), ['staged: ' f{1}]);
end
st = splitlines(regexprep(tk.run({'git', '-C', dst, 'status', '--porcelain', '--untracked-files=all'}), '\s+$', ''));
tc.verifyEmpty(st(cellfun(@(x) numel(x) > 1 && x(2) ~= ' ', st)), 'everything staged, nothing untracked');

% opens in a fresh MATLAB: toolkit referenced, its manager and dictionaries resolve
res = fullfile(r, 'result.json');
m = ['p = openProject(' q(dst) '); r.refs = arrayfun(@(x) char(x.Project.Name), p.ProjectReferences, ''UniformOutput'', false);' ...
     ' r.which = which(''toolkit''); r.cache = Simulink.fileGenControl(''get'', ''CacheFolder'');' ...
     ' d = Simulink.data.dictionary.open(''heater.sldd''); r.sources = d.DataSources; close(d);' ...
     ' d = Simulink.data.dictionary.open(''heater.sldd''); r.dt = class(getValue(getEntry(getSection(d, ''Design Data''), ''NumScal0p01_s16''))); close(d);' ...
     ' fid = fopen(' q(res) ', ''w''); fwrite(fid, jsonencode(r)); fclose(fid);'];
[s, out] = tk.run({mb, '-batch', m});
tc.assertEqual(s, 0, out);
v = jsondecode(fileread(res));
tc.verifyEqual(cellstr(v.refs), {'toolkit'});
tc.verifyEqual(v.which, fullfile(dst, 'toolkit', 'manager', 'toolkit.m'));
tc.verifyEqual(v.cache, fullfile(dst, 'work', 'cache'));
tc.verifyEqual(sort(cellstr(v.sources)), {'heater_gen.sldd'; 'toolkit.sldd'});
tc.verifyEqual(v.dt, 'Simulink.NumericType', 'a toolkit type resolves through heater.sldd');
end

function sha = make_fixture(fx)
% the working tree (tracked + untracked, not ignored, no work/) as a new repo tagged v0.0.0
root = fileparts(fileparts(mfilename('fullpath')));
f = splitlines(tk.run({'git', '-C', root, '-c', 'core.quotepath=off', 'ls-files', '-co', '--exclude-standard'}))';
f = f(~cellfun(@isempty, f) & ~startsWith(f, 'work/'));
for k = 1:numel(f)
    s = fullfile(root, f{k});
    if ~isfile(s), continue; end                                 % deleted, not yet committed
    d = fileparts(fullfile(fx, f{k}));
    if ~isfolder(d), mkdir(d); end
    copyfile(s, fullfile(fx, f{k}));
end
id = {'-c', 'user.name=fixture', '-c', 'user.email=fixture@example.invalid'};
tk.run({'git', 'init', '-q', fx});
tk.run({'git', '-C', fx, 'add', '-A'});
tk.run([{'git', '-C', fx}, id, {'commit', '-q', '-m', 'fixture'}]);
tk.run({'git', '-C', fx, 'tag', 'v0.0.0'});
sha = strtrim(tk.run({'git', '-C', fx, 'rev-parse', 'HEAD'}));
end

function s = q(p)
% a MATLAB char literal
s = ['''' strrep(p, '''', '''''') ''''];
end
