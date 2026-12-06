%BUILD_TIMERS_TEST Build timers_test.slx: lib_timers blocks in all modes and options (PT from
% parameter / Simulink.Parameter / input port, R and ET shown/hidden, TaskRate 0.01/0.02/0.1 and
% Simulink.Parameter, 16/32-bit time, IC, start lock), the MAT input, MIL/SIL harnesses, the
% oracle baseline (timer_oracle) and the "Timers" suite in toolkit_test.mldatx.
% Re-run after changing a timer block (deletes and recreates everything).

proj = currentProject; td = fullfile(char(proj.RootFolder),'tests');
mdl = 'timers_test'; Ts = 0.01; N0 = 800; NT = 65610; N = N0 + NT;   % random part + long-hold tail
prm = containers.Map({'TIMER_PT_TEST','TIMER_TS_TEST'}, {0.07, 0.02});   % test Simulink.Parameters
T = { % instance  block       parameters                                       R  PTin ET  oracle mode
    'TON_a'     'TON'       {'PT','0.05'}                                      1  0  1  'TON'
    'TON_0'     'TON'       {'PT','0'}                                         0  0  1  'TON'
    'TON_in'    'TON'       {}                                                 1  1  1  'TON'
    'TON_ts2'   'TON'       {'PT','0.05','TaskRate','0.02'}                    0  0  1  'TON'
    'TON_ts10'  'TON'       {'PT','0.3','TaskRate','0.1'}                      0  0  1  'TON'
    'TON_u16'   'TON'       {'PT','0.07','WordLength','16'}                    0  0  1  'TON'
    'TON_cal'   'TON'       {'PT','TIMER_PT_TEST'}                             0  0  1  'TON'
    'TON_tsp'   'TON'       {'PT','0.04','TaskRate','TIMER_TS_TEST'}           0  0  1  'TON'
    'TON_4ms'   'TON'       {'PT','0.004'}                                     0  0  1  'TON'
    'TON_14ms'  'TON'       {'PT','0.014'}                                     0  0  1  'TON'
    'TON_max'   'TON'       {'PT','655.33','TaskRate','0.02','WordLength','16'} 0 0  1  'TON'
    'TOF_a'     'TOF'       {'PT','0.05'}                                      1  0  1  'TOF'
    'TOF_in'    'TOF'       {}                                                 0  1  1  'TOF'
    'TP_a'      'TP'        {'PT','0.05'}                                      1  0  1  'TP'
    'TP_in'     'TP'        {}                                                 0  1  1  'TP'
    'TPR_a'     'TP'        {'PT','0.05','Retriggerable','on'}                 1  0  1  'TPR'
    'TPR_in'    'TP'        {'Retriggerable','on'}                             0  1  0  'TPR'
    'TONR_a'    'TONR'      {'PT','0.1'}                                       1  0  1  'TONR'
    'TONR_in'   'TONR'      {}                                                 1  1  1  'TONR'
    'DEB_0'     'Debounce'  {'PT','0.03','PT_off','0.05'}                      0  0  1  'DEB'
    'DEB_1'     'Debounce'  {'PT','0.04','PT_off','0.02','IC','1'}             1  0  1  'DEB'
    'DEB_in'    'Debounce'  {}                                                 1  1  1  'DEB'
    'BLINK_a'   'Blinker'   {'PT','0.03','PT_off','0.02'}                      1  0  1  'BLINK'
    'BLINK_in'  'Blinker'   {}                                                 0  1  1  'BLINK'
    'MOO_free'  'MinOnOff'  {'PT','0.05','PT_off','0.04'}                      1  0  1  'MINONOFF'
    'MOO_lock'  'MinOnOff'  {'PT','0.03','PT_off','0.06','IC','1','StartLocked','on'} 0 0 1 'MINONOFF'
    'MOO_in'    'MinOnOff'  {'StartLocked','on'}                               1  1  1  'MINONOFF'
    'WDG_a'     'Watchdog'  {'PT','0.06'}                                      1  0  1  'WDG'
    'WDG_u16'   'Watchdog'  {'PT','0.09','WordLength','16'}                    0  0  1  'WDG'
    'TOF_u16'   'TOF'       {'PT','0.05','WordLength','16'}                    1  0  1  'TOF'
    'TP_u16'    'TP'        {'PT','0.05','WordLength','16'}                    0  0  1  'TP'
    'TONR_u16'  'TONR'      {'PT','0.1','WordLength','16'}                     1  0  1  'TONR'
    'DEB_14ms'  'Debounce'  {'PT','0.004','PT_off','0.014'}                    0  0  1  'DEB'
    'DEB_u16'   'Debounce'  {'PT','0.03','PT_off','0.05','WordLength','16'}    0  0  1  'DEB'
    'BLINK_u16' 'Blinker'   {'PT','0.03','PT_off','0.02','WordLength','16'}    0  0  1  'BLINK'
    'MOO_u16'   'MinOnOff'  {'PT','0.05','PT_off','0.04','WordLength','16'}    0  0  1  'MINONOFF'
    'CORE_tof'  'TimerCore' {'Mode','TOF','PT','0.04'}                         0  0  1  'TOF'
    'CORE_deb'  'TimerCore' {'Mode','DEB','PT','0.02','PT_off','0.03','IC','1'} 0  0  1  'DEB'};

% ---- inputs (all at 0.01 s; PT/PT_off in TimeScal0p01_u32 stored units)
% IN: high at t = 0, runs of 1..8 steps, then long holds, then random runs of 1..15 steps.
% R: rare single and multi-step pulses. PT/PT_off: steps between 0 and 0.12 s every 3..40 steps.
% Tail (NT steps): IN high for 656 s, then low: u16 ET saturates at 655.35 s without an overflow
% diagnostic (MinOnOff counts through the whole dwell), TON_max expires, MinOnOff still switches off.
rng(2026);
runs = [1 1 2 1 3 2 4 3 5 4 6 5 7 6 8 3 1 1 1 1 2 2 10 12 15 20 25 30 2 1];
while sum(runs) < N0, runs(end+1) = randi(15); end %#ok<SAGROW>
IN = logical(repelem(mod(0:numel(runs)-1,2) == 0, runs))'; IN = [IN(1:N0); true(NT-10,1); false(10,1)];
R = false(N0,1); R([150 151 300 450:453 620]) = true; R = [R | rand(N0,1) < 0.01; false(NT,1)];
lv = [0 1 2 3 5 8 12]; pts = @(first) [first; repelem(lv(randi(numel(lv), 60, 1))', randi([3 40], 60, 1))];
hold_ = @(x) uint32([x(1:N0); repmat(x(N0), NT, 1)]);
PTin = hold_(pts(repmat(5,20,1))); PToffin = hold_(pts(repmat(3,15,1)));
t = (0:N-1)'*Ts;

% ---- test parameters in toolkit_test.sldd (TaskRate and PT given as Simulink.Parameter)
dd = Simulink.data.dictionary.open('toolkit_test.sldd'); sec = getSection(dd,'Design Data');
for nm = keys(prm)
    p = Simulink.Parameter(prm(nm{1})); p.StorageClass = 'ExportedGlobal';
    if strcmp(nm{1},'TIMER_PT_TEST'), p.DataType = 'TimeScal0p01_u32'; p.Description = 'timers_test: tunable PT of TON_cal [s]';
    else, p.StorageClass = 'Auto'; p.Description = 'timers_test: TaskRate of TON_tsp [s]'; end
    if exist(sec, nm{1}), setValue(getEntry(sec,nm{1}), p); else, addEntry(sec, nm{1}, p); end
end
saveChanges(dd);

% ---- model
if bdIsLoaded(mdl), close_system(mdl,0); end
f = fullfile(td,[mdl '.slx']); if isfile(f), delete(f); end
new_system(mdl); set_param(mdl,'DataDictionary','toolkit_test.sldd');
load_system('toolkit_test'); load_system('lib_timers');
cs = copy(getActiveConfigSet('toolkit_test')); cs.Name = 'ToolkitERT';
attachConfigSet(mdl, cs, true); setActiveConfigSet(mdl, cs.Name);
set_param(cs,'IntegerOverflowMsg','error','IntegerSaturationMsg','error');   % library blocks must not overflow/saturate (toolkit_test allows both: corner-case tests)
set_param(mdl,'StopTime',num2str((N-1)*Ts));
inT = {'IN','boolean'; 'R','boolean'; 'PT','TimeScal0p01_u32'; 'PT_off','TimeScal0p01_u32'};
for k = 1:4
    add_block('simulink/Sources/In1',[mdl '/' inT{k,1}],'OutDataTypeStr',inT{k,2}, ...
        'SampleTime',num2str(Ts),'Position',[40 60*k 70 60*k+14]);
end
for i = 1:size(T,1)
    [nm, blk, pv, useR, ptIn, useET] = T{i,1:6};
    a = pv;
    if useR && ~strcmp(blk,'TONR'), a = [a {'ShowR','on'}]; end %#ok<AGROW>
    if ptIn, a = [a {'PTSource','Input port'}]; end %#ok<AGROW>
    if useET, a = [a {'ShowET','on'}]; end %#ok<AGROW>
    y0 = 40 + (i-1)*110;
    add_block(['lib_timers/' blk],[mdl '/' nm],'Position',[300 y0 420 y0+80], a{:});
end
w = warning('off','lib_timers:PTRounded');
try, set_param(mdl,'SimulationCommand','update'); catch, end   % runs the mask inits (ports)
warning(w);

Z = containers.Map(); oracleInfo = strings(0);
for i = 1:size(T,1)
    [nm, blk, pv, useR, ptIn, useET, mode] = T{i,:};
    b = [mdl '/' nm]; q = struct('PT','1','TaskRate','0.01','WordLength','32','PT_off','1','IC','0','StartLocked','off');
    for k = 1:2:numel(pv), q.(pv{k}) = pv{k+1}; end
    ins = {'IN'};
    if useR || strcmp(blk,'TONR'), ins{end+1} = 'R'; end %#ok<SAGROW>
    usesOff = any(strcmp(mode,{'DEB','BLINK','MINONOFF'}));
    if ptIn, ins{end+1} = 'PT'; if usesOff, ins{end+1} = 'PT_off'; end, end %#ok<SAGROW>
    ph = get_param(b,'PortHandles');
    assert(numel(ph.Inport) == numel(ins) && numel(ph.Outport) == 1 + useET, '%s: ports', nm);
    for k = 1:numel(ins), add_line(mdl,[ins{k} '/1'],sprintf('%s/%d',nm,k),'autorouting','on'); end
    add_out(mdl,[nm '/1'],['y_' nm '_Q'],y_of(b));
    if useET, add_out(mdl,[nm '/2'],['y_' nm '_ET'],y_of(b)+30); end
    % oracle at the block's task steps
    num = @(s) ifelse_num(s, prm);
    ts = num(q.TaskRate); ms = round(ts*1000);
    if mod(ms,100) == 0, r = 0.1; elseif mod(ms,10) == 0, r = 0.01; else, r = 0.001; end
    stp = round(ts/Ts); kk = 1:stp:N;
    % parameter presets: expiry from the physical time, rounded up to whole task steps
    ticks = @(v) ceil(round(v/ts*1e6)/1e6)*round(ts/r);
    if ptIn, P = PTin(kk); Poff = PToffin(kk); else, P = ticks(num(q.PT)); Poff = ticks(num(q.PT_off)); end
    [Qz, Ez] = timer_oracle(mode, IN(kk), R(kk) & (useR || strcmp(blk,'TONR')), P, Poff, ...
        round(ts/r), num(q.IC), strcmp(q.StartLocked,'on'), 2^str2double(q.WordLength) - 1);
    Z(['y_' nm '_Q']) = Qz; if useET, Z(['y_' nm '_ET']) = Ez; end
end
save_system(mdl, f); addFile(proj, f);

ds = Simulink.SimulationData.Dataset;                         % element order = inport order
ntp = numerictype(0, 32, str2double('1e-2'), 0);             % TimeScal0p01_u32, exact stored ints
v = {IN, R, reinterpretcast(fi(double(PTin),0,32,0), ntp), reinterpretcast(fi(double(PToffin),0,32,0), ntp)};
for k = 1:4, ds = ds.addElement(timeseries(v{k}, t, 'Name',inT{k,1}), inT{k,1}); end
inFile = fullfile(td,'timers_test_input.mat'); save(inFile,'ds'); addFile(proj, inFile);

% ---- harnesses
sltest.harness.create(mdl,'Name',[mdl '_MIL'],'Source','Inport','Sink','Outport','Description','MIL harness');
sltest.harness.create(mdl,'Name',[mdl '_SIL'],'Source','Inport','Sink','Outport','VerificationMode','SIL', ...
    'Description','SIL harness (Model block in SIL mode)');
save_system(mdl);

% ---- oracle baseline: signal structure from a MIL run, values from Z
h = [mdl '_MIL']; sltest.harness.load(mdl, h);
o = sim(Simulink.SimulationInput(h).setExternalInput(ds)); close_system(h, 0);
bl = o.yout;
assert(bl.numElements == Z.Count, '%d outputs vs %d oracles', bl.numElements, Z.Count);
for k = 1:bl.numElements
    el = bl.getElement(k); vv = el.Values; z = Z(el.Name);
    assert(numel(vv.Time) == numel(z), '%s: %d logged vs %d oracle samples', el.Name, numel(vv.Time), numel(z));
    if isfi(vv.Data), nt = numerictype(vv.Data); vv.Data = reinterpretcast(fi(double(z), 0, nt.WordLength, 0), nt);
    else, vv.Data = logical(z); end
    el.Values = vv; bl = bl.setElement(k, el);
end
blFile = fullfile(td,'timers_test_baseline.mat'); save(blFile,'bl'); addFile(proj, blFile);

% ---- "Timers" suite in toolkit_test.mldatx (recreated)
tf = sltest.testmanager.load(fullfile(td,'toolkit_test.mldatx'));
ts_ = getTestSuites(tf); old = ts_(strcmp({ts_.Name},'Timers')); if ~isempty(old), remove(old); end
ts_ = createTestSuite(tf,'Timers');
for md = ["MIL","SIL"]
    tc = createTestCase(ts_,'baseline',"Timers_" + md);
    setProperty(tc,'Model',mdl,'HarnessOwner',mdl,'HarnessName',[mdl '_' char(md)]);
    tin = addInput(tc, inFile); map(tin, 0);
    bc = addBaselineCriteria(tc, blFile); bc.AbsTol = 0;
end
add_pil_case(ts_, mdl, 'Timers_PIL', inFile, blFile);       % RP2040 board, tag PIL
dflt = getTestCases(ts_); dflt = dflt(~startsWith({dflt.Name},'Timers_')); for k = 1:numel(dflt), remove(dflt(k)); end
saveToFile(tf);
fprintf('%s: %d instances, %d outputs, N=%d, %d IN edges, %d R steps\n', mdl, size(T,1), Z.Count, N, ...
    sum(IN ~= [false; IN(1:end-1)]), sum(R));

function add_out(mdl, src, nm, y)
add_block('simulink/Sinks/Out1',[mdl '/' nm],'Position',[560 y 590 y+14]);
h = add_line(mdl, src, [nm '/1']); set_param(h,'Name',nm);
end

function y = y_of(b)
p = get_param(b,'Position'); y = p(2);
end

function v = ifelse_num(s, prm)
if isKey(prm, s), v = prm(s); else, v = str2double(s); end
end
