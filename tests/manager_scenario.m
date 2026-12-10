function manager_scenario(phase)
%MANAGER_SCENARIO Scenario steps of toolkit_manager_test that need an open consumer project; run
%   by the test in a separate `matlab -batch` process opened on a project made by `toolkit new`
%   (this file comes from the fixture's toolkit submodule). Any failed check is an error, so the
%   process exits non-zero.
%   manager_scenario('phase2'): io add -> module add -> connect -> disconnect -> io remove, each
%   step first with a failure injected after every write step (state must be unchanged), then
%   for real; module update / simulation / code build; user dictionary entry kept by generate;
%   edit-level rejections.
root = char(currentProject().RootFolder);
cd(root);
switch phase
    case 'phase2', phase2(root);
end
fprintf('manager_scenario %s: OK\n', phase);
end

function phase2(root)
p = tk.json_read('project.json');                 % tasks fast 0.01, slow 0.05
usr = Simulink.data.dictionary.open(fullfile(root, 'sldd', [p.name '.sldd']));
v = Simulink.Parameter(0.02); v.DataType = 'double';
addEntry(getSection(usr, 'Design Data'), 'Ts_sensor', v);       % a user entry named like ours
saveChanges(usr);

w = {'project.json', 'gen.sldd', 'target'};      % write steps of every command
step(w, 'io', 'add', 'temp_in', 'AIN');
step(w, 'io', 'add', 'heater_pwm', 'PWMO', 'Freq', '1000');
step([w {'model'}], 'module', 'add', 'temp_scale', 'Task', 'slow', 'In', 'temp_in:mUScal0p1_u16', ...
    'Out', 'temp:TempScal0p01_s16');
step([w {'model'}], 'module', 'add', 'heater_ctrl', 'Task', 'fast', 'In', 'temp:TempScal0p01_s16', ...
    'Out', 'heater_pwm:PctScal0p01_u16, on:boolean');
step(w, 'connect', 'auto', 'Yes', 'true');
p = tk.json_read('project.json');
pairs = cellfun(@(c) [c.producer '>' c.consumer], p.connections, 'UniformOutput', false);
assert(isequal(sort(pairs), sort({'io.temp_in>temp_scale.temp_in', 'temp_scale.temp>heater_ctrl.temp', ...
    'heater_ctrl.heater_pwm>io.heater_pwm'})), 'connect auto: %s', strjoin(pairs, ', '));

% modules: single rate, simulate alone, build with ProjectERT_SIL
for m = {'temp_scale', 0.05; 'heater_ctrl', 0.01}'
    load_system(m{1});
    assert(strcmp(get_param(m{1}, 'DataDictionary'), [p.name '.sldd']));
    cs = getActiveConfigSet(m{1});
    assert(strcmp(cs.SourceName, 'ProjectERT_SIL'));
    set_param(m{1}, 'SimulationCommand', 'update');
    st = Simulink.BlockDiagram.getSampleTimes(m{1});
    d = [st.Value];
    d = d(1:2:end);
    assert(isequal(unique(d(isfinite(d) & d > 0)), m{2}), '%s rates: %s', m{1}, mat2str(d));
    sim(m{1}, 'StopTime', '1');
    close_system(m{1}, 0);
end
slbuild('temp_scale');
assert(isfile(fullfile(root, 'work', 'codegen', 'temp_scale_ert_rtw', 'temp_scale.c')), 'SIL code of temp_scale');

% generate keeps the user's dictionary entry and writes ours
toolkit generate
gen = getSection(Simulink.data.dictionary.open(fullfile(root, 'sldd', [p.name '_gen.sldd'])), 'Design Data');
assert(getValue(getEntry(gen, 'Ts_temp_scale')).Value == 0.05 && getValue(getEntry(gen, 'Ts_heater_ctrl')).Value == 0.01);
assert(~exist(gen, 'Ts_sensor'));
usr = Simulink.data.dictionary.open(fullfile(root, 'sldd', [p.name '.sldd']));
assert(getValue(getEntry(getSection(usr, 'Design Data'), 'Ts_sensor')).Value == 0.02, 'Ts_sensor kept');

step(w, 'disconnect', 'temp_scale.temp', 'heater_ctrl.temp');
reject('toolkit:inUse', 'io', 'remove', 'heater_pwm');
step(w, 'io', 'remove', 'heater_pwm', 'Cascade', 'true');
p = tk.json_read('project.json');
assert(isscalar(p.connections) && isscalar(p.interfaces), 'after io remove');

% edit level: accepted / rejected
toolkit io add flow_pulses CNT MaxFreq 1000                % no consumer: fine until build
toolkit io add start_btn DI
toolkit io add status_led DO
reject('toolkit:invalid', 'io', 'add', 'temp_scale', 'DI');               % duplicate global name
reject('toolkit:invalid', 'module', 'add', 'io', 'Task', 'fast');        % reserved name
reject('toolkit:invalid', 'io', 'add', 'x1', 'XYZ');                     % unknown kind
reject('toolkit:invalid', 'io', 'add', 'x2', 'DI', 'Freq', '10');        % setting of another kind
reject('toolkit:invalid', 'connect', 'io.start_btn', 'io.status_led');   % io -> io
reject('toolkit:invalid', 'connect', 'io.temp_in', 'heater_ctrl.temp');  % type mismatch
reject('toolkit:invalid', 'module', 'add', 'm3', 'Task', 'medium');      % unknown task
reject('toolkit:invalid', 'module', 'add', 'm4', 'Task', 'fast', 'In', 'a:double');   % type
end

function step(tags, varargin)
% the command fails after each write step TAG with the state unchanged, then succeeds
for t = tags
    s0 = state();
    msg = '';
    setenv('TOOLKIT_FAIL_AT', t{1});
    try
        toolkit(varargin{:});
        ok = false;
    catch me
        ok = strcmp(me.identifier, 'toolkit:injected');
        msg = me.message;
    end
    setenv('TOOLKIT_FAIL_AT', '');
    assert(ok, 'toolkit %s: no injected failure after %s (%s)', strjoin(varargin, ' '), t{1}, msg);
    d = diff_state(s0, state());
    assert(isempty(d), 'toolkit %s, failure after %s: changed %s', strjoin(varargin, ' '), t{1}, strjoin(d, ', '));
end
toolkit(varargin{:});
end

function reject(id, varargin)
try
    toolkit(varargin{:});
    error('scenario:accepted', 'toolkit %s was accepted', strjoin(varargin, ' '));
catch me
    assert(strcmp(me.identifier, id), 'toolkit %s: %s (%s)', strjoin(varargin, ' '), me.identifier, me.message);
end
end

function s = state()
% every project file (not .git, toolkit, work) with its bytes
d = dir(fullfile(pwd, '**', '*'));
d = d(~[d.isdir]);
f = fullfile({d.folder}, {d.name});
f = f(~startsWith(f, fullfile(pwd, {'.git', 'toolkit', 'work'})));
s = containers.Map();
for k = 1:numel(f)
    fid = fopen(f{k}, 'r');
    s(f{k}) = fread(fid, Inf, '*uint8')';
    fclose(fid);
end
end

function d = diff_state(a, b)
k = union(keys(a), keys(b));
d = k(cellfun(@(x) ~isKey(a, x) || ~isKey(b, x) || ~isequal(a(x), b(x)), k));
end
