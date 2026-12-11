function varargout = manager_fixture(cmd, varargin)
%MANAGER_FIXTURE Shared fixture of the project manager tests (toolkit_manager_test,
%   toolkit_firmware_test): one `toolkit new` project made from a fixture repo, reused by every
%   scenario of the MATLAB session.
%   [dst, sha, r] = manager_fixture('base')    the base project (made on first use)
%   manager_fixture('scenario', tc, phase)      manager_scenario(phase) in a separate MATLAB on a copy
%   manager_fixture('clear')                    delete the base project
switch cmd
    case 'base',     [varargout{1:3}] = base_project();
    case 'clear',    base_project('clear');
    case 'scenario', scenario(varargin{:});
end
end

function scenario(tc, phase)
% manager_scenario(phase) in a separate MATLAB, on a copy of the base project
[dst, ~, r] = base_project();
work = fullfile(r, [phase ' copy'], 'heater');
mkdir(fileparts(work));
tk.run({'cp', '-a', dst, work});
cleanup = onCleanup(@() rmdir(fileparts(work), 's'));
m = ['openProject(' q(work) '); manager_scenario(''' phase ''')'];
[s, out] = tk.run({fullfile(matlabroot, 'bin', 'matlab'), '-batch', m});
tc.verifyEqual(s, 0, out);
tc.verifySubstring(out, ['manager_scenario ' phase ': OK']);
end

function [dst, sha, r] = base_project(cmd)
% one `toolkit new` (fixture repo, default Ref, a space in the path) shared by the scenarios;
% base_project('clear') deletes it
persistent b
if nargin && strcmp(cmd, 'clear')
    if ~isempty(b) && isfolder(b.r), rmdir(b.r, 's'); end
    b = [];
    return
end
if isempty(b)
    r = tempname;
    mkdir(r);
    fx = fullfile(r, 'fixture');
    sha = make_fixture(fx);
    dst = fullfile(r, 'my projects', 'heater');
    mkdir(fileparts(dst));
    m = ['addpath(' q(fullfile(fx, 'manager')) '); toolkit new ' q(dst) ...
         ' Tasks ''fast:0.01, slow:0.05'' Source ' q(fx)];
    [s, out] = tk.run({fullfile(matlabroot, 'bin', 'matlab'), '-batch', m});
    assert(s == 0, 'toolkit new failed:\n%s', out);
    b = struct('dst', dst, 'sha', sha, 'r', r);
end
dst = b.dst; sha = b.sha; r = b.r;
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
