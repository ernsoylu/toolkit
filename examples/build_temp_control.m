%BUILD_TEMP_CONTROL Build examples/temp_control.slx, a consumer of the toolkit, and its saved trace
% examples/temp_control_io.mat (input Dataset ds, expected outputs ex, stop time stop: the StopTime of
% the referenced configuration is not the example's to change).
% The model links only to toolkit.sldd and uses its strict configuration ToolkitERT by reference,
% as a project outside this repository would. A temperature sample (temp, new sample flag) is
% range-checked (lib_signal/RangeCheck), qualified (lib_signal/SignalQualifier: freshness, hold of
% the last good value, substitution), and drives a PI heater controller (lib_signal/PI, output
% 0 .. 100 %). While the temperature is not usable (INVALID / NOT_AVAILABLE) the integrator is reset
% and the heater is off.
% The trace covers startup without samples, a steady valid signal (identical samples), a loss
% (hold, then substitution), recovery and an implausible sample. The expected outputs come from the
% oracle at the end of this file (exact stored-integer math), not from simulation.
% Checked by toolkit_checks_test/testConsumerExample (MIL and SIL).

proj = currentProject; ed = fullfile(char(proj.RootFolder), 'examples');
mdl = 'temp_control'; Ts = 0.01; N = 1200; t = (0:N-1)' * Ts;
TT = 'NumScal0p01_s16';                                          % degC and %, step 0.01

% ---- input trace (stored integers, 0.01 degC)
temp = round(linspace(1800, 5600, N))';                          % 18 -> 56 degC
temp(201:400) = 4000;                                            % constant: identical fresh samples
fresh = false(N,1); fresh(101:10:N) = true;                      % a sample every 0.1 s from 1 s
fresh(501:850) = false;                                          % loss 5.0 .. 8.5 s
temp(951) = 20000;                                               % implausible 200 degC at 9.5 s
sp = 5000 * ones(N,1); sp(1:600) = 4500;                         % setpoint 45 -> 50 degC

% ---- model
if bdIsLoaded(mdl), close_system(mdl, 0); end
f = fullfile(ed, [mdl '.slx']); if isfile(f), delete(f); end
new_system(mdl); set_param(mdl, 'DataDictionary', 'toolkit.sldd');
ref = Simulink.ConfigSetRef; ref.Name = 'ToolkitERT_ref'; ref.SourceName = 'ToolkitERT';
attachConfigSet(mdl, ref); setActiveConfigSet(mdl, ref.Name);
load_system('lib_signal');
inp = {'temp', TT; 'temp_new', 'boolean'; 'setpoint', TT};      % port order = Dataset order
for k = 1:3
    add_block('simulink/Sources/In1', [mdl '/' inp{k,1}], 'OutDataTypeStr', inp{k,2}, 'SampleTime', num2str(Ts), ...
        'Position', [40 60+80*k 70 74+80*k]);
end
add_block('lib_signal/RangeCheck', [mdl '/plausible'], 'T', TT, 'Lo', '-40', 'Hi', '150', 'Subst', '0', 'Position', [140 120 270 190]);
add_block('simulink/Logic and Bit Operations/Logical Operator', [mdl '/ok'], 'Operator', 'NOT', 'Position', [320 165 350 195]);
add_block('lib_signal/SignalQualifier', [mdl '/qualify'], 'T', TT, 'Timeout', '0.3', 'Hold', '1', 'Subst', '20', ...
    'Position', [400 120 530 220]);
add_block('simulink/Sources/Constant', [mdl '/valid'], 'Value', 'SigQual.VALID', 'OutDataTypeStr', 'Enum: SigQual', 'Position', [560 250 640 270]);
add_block('simulink/Sources/Constant', [mdl '/substituted'], 'Value', 'SigQual.SUBSTITUTED', 'OutDataTypeStr', 'Enum: SigQual', 'Position', [560 310 640 330]);
add_block('simulink/Logic and Bit Operations/Relational Operator', [mdl '/is_valid'], 'Operator', '==', 'InputSameDT', 'on', 'Position', [680 220 710 260]);
add_block('simulink/Logic and Bit Operations/Relational Operator', [mdl '/is_subst'], 'Operator', '==', 'InputSameDT', 'on', 'Position', [680 280 710 320]);
add_block('simulink/Logic and Bit Operations/Logical Operator', [mdl '/usable'], 'Operator', 'OR', 'AllPortsSameDT', 'on', 'Position', [750 230 780 310]);
add_block('simulink/Logic and Bit Operations/Logical Operator', [mdl '/reset'], 'Operator', 'NOT', 'Position', [820 300 850 330]);
add_block('simulink/Math Operations/Sum', [mdl '/control_error'], 'Inputs', '+-', 'IconShape', 'rectangular', ...
    'OutDataTypeStr', TT, 'SaturateOnIntegerOverflow', 'on', 'Position', [600 60 630 120]);
add_block('lib_signal/PI', [mdl '/heater_pi'], 'T', TT, 'Ty', TT, 'Kp', '5', 'Ki', '0.5', 'YMin', '0', 'YMax', '100', ...
    'Position', [900 60 1030 130]);
add_block('simulink/Sources/Constant', [mdl '/heater_off'], 'Value', '0', 'OutDataTypeStr', TT, 'Position', [960 180 1010 200]);
add_block('simulink/Signal Routing/Switch', [mdl '/heater_select'], 'Criteria', 'u2 ~= 0', 'Position', [1080 60 1120 200]);
outs = {'heater', 'heater_select/1'; 'temp_q', 'qualify/2'; 'temp_used', 'qualify/1'};
for k = 1:3
    add_block('simulink/Sinks/Out1', [mdl '/' outs{k,1}], 'Position', [1180 60+60*k 1210 74+60*k]);
end
ln = {'temp/1','plausible/1'; 'plausible/2','ok/1'; 'temp/1','qualify/1'; 'temp_new/1','qualify/2'; 'ok/1','qualify/3'
      'setpoint/1','control_error/1'; 'qualify/1','control_error/2'; 'control_error/1','heater_pi/1'
      'qualify/2','is_valid/1'; 'valid/1','is_valid/2'; 'qualify/2','is_subst/1'; 'substituted/1','is_subst/2'
      'is_valid/1','usable/1'; 'is_subst/1','usable/2'; 'usable/1','reset/1'; 'reset/1','heater_pi/2'
      'heater_pi/1','heater_select/1'; 'usable/1','heater_select/2'; 'heater_off/1','heater_select/3'};
for k = 1:size(ln, 1), add_line(mdl, ln{k,1}, ln{k,2}, 'autorouting', 'on'); end
for k = 1:3                                                      % named: the logged outputs carry the port names
    h = add_line(mdl, outs{k,2}, [outs{k,1} '/1'], 'autorouting', 'on'); set_param(h, 'Name', outs{k,1});
end
add_block('simulink/Sinks/Terminator', [mdl '/plausible_y'], 'Position', [320 125 340 145]);
add_line(mdl, 'plausible/1', 'plausible_y/1', 'autorouting', 'on');
add_block('simulink/Sinks/Terminator', [mdl '/age_unused'], 'Position', [580 200 600 220]);
add_line(mdl, 'qualify/3', 'age_unused/1', 'autorouting', 'on');
set_param(mdl, 'Description', ['Toolkit consumer example: temperature qualification (RangeCheck, SignalQualifier) ' ...
    'and PI heater control with output limiting; heater off while the temperature is not usable.']);
save_system(mdl, f); addFile(proj, f);

% ---- trace and expected outputs
nt = numerictype(1, 16, 0.01, 0);
ft = fi(zeros(N,1), nt); ft.int = int16(temp); fs = fi(zeros(N,1), nt); fs.int = int16(sp);
ds = Simulink.SimulationData.Dataset;
ds = ds.addElement(timeseries(ft, t, 'Name', 'temp'), 'temp');
ds = ds.addElement(timeseries(fresh, t, 'Name', 'temp_new'), 'temp_new');
ds = ds.addElement(timeseries(fs, t, 'Name', 'setpoint'), 'setpoint');
ex = oracle(temp, fresh, sp); stop = (N-1)*Ts;
io = fullfile(ed, 'temp_control_io.mat'); save(io, 'ds', 'ex', 'stop'); addFile(proj, io);
q = ex.temp_q;
fprintf('%s: %d steps; quality: NOT_AVAILABLE %d, VALID %d, SUBSTITUTED %d, INVALID %d\n', mdl, N, ...
    sum(q == 3), sum(q == 1), sum(q == 2), sum(q == 0));

% ======================================================================
function ex = oracle(temp, fresh, sp)
% stored integers (0.01 degC / 0.01 %); SigQual: INVALID 0, VALID 1, SUBSTITUTED 2, NOT_AVAILABLE 3
n = numel(temp); to = 30; toh = 130; subst = 2000;               % 0.3 s, + 1 s hold, 20 degC
age = 65535; held = 0; seen = false; A = 0;                       % PI: Kp 5 = 5/1, Ki*Ts 0.005 = 1/200
ex = struct('heater', zeros(n,1), 'temp_q', zeros(n,1), 'temp_used', zeros(n,1));
for k = 1:n
    ok = temp(k) >= -4000 && temp(k) <= 15000;
    if fresh(k) && ok, age = 0; held = temp(k); seen = true; else, age = min(age + 1, 65535); end
    if ~seen, y = subst; q = 3; elseif age <= to, y = held; q = 1; elseif age <= toh, y = held; q = 2; else, y = subst; q = 0; end
    usable = q == 1 || q == 2;
    e = sp(k) - y;
    if ~usable
        A = 0;
    else                                                          % conditional integration (anti-windup)
        An = min(max(A + e, 0), 10000 * 200); v = e * 5 + rnd(An, 200);
        if ~((v > 10000 && e > 0) || (v < 0 && e < 0)), A = An; end
    end
    u = min(max(e * 5 + rnd(A, 200), 0), 10000);
    ex.heater(k) = usable * u; ex.temp_q(k) = q; ex.temp_used(k) = y;
end
end

function q = rnd(n, d)
% n/d rounded half away from zero
q = sign(n) .* floor((2*abs(n) + d) ./ (2*d));
end
