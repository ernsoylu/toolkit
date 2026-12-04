%BUILD_SIGNAL_TEST Build signal_test.slx: every lib_signal block in two configurations (a scaled
% signed type NumScal0p01_s16 and an unsigned integer IntScal_u16 "ADC" signal), the MAT input,
% MIL/SIL harnesses, the oracle baseline and the "Signal" test suite in toolkit_test.mldatx.
% Re-run after changing a lib_signal block (deletes and recreates everything).
% Inputs: a (0.01 steps): rest, steps, ramp, then a random walk with jumps; b (counts 0 .. 4095):
% the breakpoints and their neighbours, then a random walk with spikes; r: sparse resets.
% The oracle works on stored integers with exact integer / rational math written from the block
% definitions (gains as exact fractions given here, not taken from the mask code), not from simulation.

proj = currentProject; td = fullfile(char(proj.RootFolder),'tests');
mdl = 'signal_test'; Ts = 0.01; N = 400;
rng(2026);
% ---- inputs (stored integers)
A = [zeros(10,1); 15000*ones(40,1); -10000*ones(40,1); round(linspace(-10000, 20000, 60))'];
while numel(A) < N
    st = randi([-300 300]); if rand < 0.08, st = randi([-8000 8000]); end
    A(end+1,1) = min(max(A(end) + st, -32000), 32000);                %#ok<SAGROW>
end
B = [2048; 100; 99; 101; 500; 499; 501; 1000; 2000; 4000; 3999; 4001; 4095; 0; 2048];
while numel(B) < N
    st = randi([-60 60]); v = B(end) + st;
    if rand < 0.05, v = randi([0 4095]); end
    B(end+1,1) = min(max(v, 0), 4095);                                %#ok<SAGROW>
end
Rr = rand(N,1) < 0.03; Rr(1:15) = false;
t = (0:N-1)'*Ts;

% ---- instances: name, block, mask parameters, input sources
I = {
 'LP_a' 'LowPassPT1'    {'T','NumScal0p01_s16','Tau','0.1','IC','0'}                                    {'a'}
 'LP_b' 'LowPassPT1'    {'T','IntScal_u16','Tau','0.5','IC','2048'}                                     {'b'}
 'RL_a' 'RateLimiter'   {'T','NumScal0p01_s16','Rise','50','Fall','120','IC','0'}                       {'a'}
 'RL_b' 'RateLimiter'   {'T','IntScal_u16','Rise','2000','Fall','5000','IC','100'}                      {'b'}
 'MA_a' 'MovingAverage' {'T','NumScal0p01_s16','N','8','IC','0'}                                        {'a'}
 'MA_b' 'MovingAverage' {'T','IntScal_u16','N','5','IC','1000'}                                         {'b'}
 'LU_b' 'Lookup1D'      {'T','IntScal_u16','Ty','NumScal0p01_s16','BP','[100 500 1000 2000 4000]', ...
                         'TB','[-40 0 25.55 80 -20]'}                                                   {'b'}
 'LU_a' 'Lookup1D'      {'T','NumScal0p01_s16','Ty','IntScal_s16','BP','[-100 0 100]','TB','[1000 0 -500]'} {'a'}
 'LS_b' 'LinearScale'   {'T','IntScal_u16','Ty','NumScal0p01_s16','Gain','0.05','Offset','400'}         {'b'}
 'LS_a' 'LinearScale'   {'T','NumScal0p01_s16','Ty','IntScal_s16','Gain','-3','Offset','10.5'}          {'a'}
 'RC_b' 'RangeCheck'    {'T','IntScal_u16','Lo','100','Hi','4000','Subst','2048'}                       {'b'}
 'RC_a' 'RangeCheck'    {'T','NumScal0p01_s16','Lo','-100.5','Hi','250.25','Subst','0'}                 {'a'}
 'GC_b' 'GradientCheck' {'T','IntScal_u16','MaxRate','20000'}                                           {'b'}
 'GC_a' 'GradientCheck' {'T','NumScal0p01_s16','MaxRate','5000'}                                        {'a'}
 'PI_a' 'PI'            {'T','NumScal0p01_s16','Ty','NumScal0p01_s16','Kp','2','Ki','0.5','YMin','-100','YMax','150'} {'a','r'}
 'PI_b' 'PI'            {'T','NumScal0p01_s16','Ty','IntScal_s16','Kp','0.35','Ki','3','YMin','-500','YMax','500'}   {'a','r'}
 'LI_a' 'LimitedIntegrator' {'T','NumScal0p01_s16','Ty','NumScal0p01_s16','K','1','Lo','-50','Hi','80','IC','10'} {'a','r'}
};

% ---- oracles (stored integers of the outputs)
Z = containers.Map();
Z('y_LP_a') = pt1(A, 11, 0);                    % N = Tau/Ts + 1
Z('y_LP_b') = pt1(B, 51, 2048);
Z('y_RL_a') = ratelim(A, 50, 120, 0);           % 50 /s * 0.01 s / 0.01 = 50 steps
Z('y_RL_b') = ratelim(B, 20, 50, 100);
Z('y_MA_a') = movavg(A, 8, 0);
Z('y_MA_b') = movavg(B, 5, 1000);
Z('y_LU_b') = lookup(B, [100 500 1000 2000 4000], [-4000 0 2555 8000 -2000]);
Z('y_LU_a') = lookup(A, [-10000 0 10000], [1000 0 -500]);
Z('y_LS_b') = sat(rnd((B - 400) * 5, 1), -32768, 32767);
Z('y_LS_a') = sat(rnd((A - 1050) * -3, 100), -32768, 32767); % gain -3 * 0.01 / 1 = -3/100
[Z('y_RC_b'), Z('y_RC_b_fault')] = rangechk(B, 100, 4000, 2048);
[Z('y_RC_a'), Z('y_RC_a_fault')] = rangechk(A, -10050, 25025, 0);
Z('y_GC_b') = gradchk(B, 200);
Z('y_GC_a') = gradchk(A, 5000);
Z('y_PI_a') = pictl(A, Rr, [2 1], [1 200], -10000, 15000);     % Kp 2*0.01/0.01, Ki*Ts 0.5*0.01 = 1/200
Z('y_PI_b') = pictl(A, Rr, [7 2000], [3 10000], -500, 500);    % Kp 0.35*0.01 = 7/2000, Ki*Ts 3*0.01*0.01 = 3/10000
Z('y_LI_a') = limint(A, Rr, [1 100], -5000, 8000, 1000);       % K*Ts 1*0.01*0.01/0.01 = 1/100

% ---- model ----
if bdIsLoaded(mdl), close_system(mdl,0); end
f = fullfile(td,[mdl '.slx']); if isfile(f), delete(f); end
new_system(mdl); set_param(mdl,'DataDictionary','toolkit_test.sldd');
load_system('toolkit_test'); load_system('lib_signal');
cs = copy(getActiveConfigSet('toolkit_test')); cs.Name = 'ToolkitERT';
attachConfigSet(mdl, cs, true); setActiveConfigSet(mdl, cs.Name);
set_param(cs,'IntegerOverflowMsg','error','IntegerSaturationMsg','error');   % library blocks must not overflow/saturate (toolkit_test allows both: corner-case tests)
set_param(mdl,'StopTime',num2str((N-1)*Ts));
inNames = {'a','b','r'}; inTypes = {'NumScal0p01_s16','IntScal_u16','boolean'};   % port order = Dataset order
for k = 1:3
    add_block('simulink/Sources/In1',[mdl '/' inNames{k}],'OutDataTypeStr',inTypes{k}, ...
        'SampleTime',num2str(Ts),'Position',[40 100*k 70 100*k+14]);
end
y0 = 40;
for i = 1:size(I,1)
    [nm, blk, prm, srcs] = I{i,:};
    add_block(['lib_signal/' blk], [mdl '/' nm], prm{:}, 'Position',[300 y0 430 y0+70]);
    for k = 1:numel(srcs), add_line(mdl, [srcs{k} '/1'], sprintf('%s/%d', nm, k), 'autorouting','on'); end
    add_out(mdl, [nm '/1'], ['y_' nm], y0+15);
    if any(strcmp(blk, 'RangeCheck')), add_out(mdl, [nm '/2'], ['y_' nm '_fault'], y0+45); end
    y0 = y0 + 100;
end
save_system(mdl, f); addFile(proj, f);

nt = slResolve('NumScal0p01_s16', mdl);
fa = fi(zeros(N,1), numerictype(1, 16, nt.Slope, 0)); fa.int = int16(A);   % scaled root inport: fi data
ds = Simulink.SimulationData.Dataset;
ds = ds.addElement(timeseries(fa, t, 'Name','a'), 'a');
ds = ds.addElement(timeseries(uint16(B), t, 'Name','b'), 'b');
ds = ds.addElement(timeseries(Rr, t, 'Name','r'), 'r');
inFile = fullfile(td,'signal_test_input.mat'); save(inFile,'ds'); addFile(proj, inFile);

% ---- harnesses ----
sltest.harness.create(mdl,'Name',[mdl '_MIL'],'Source','Inport','Sink','Outport','Description','MIL harness');
sltest.harness.create(mdl,'Name',[mdl '_SIL'],'Source','Inport','Sink','Outport','VerificationMode','SIL', ...
    'Description','SIL harness (Model block in SIL mode)');
save_system(mdl);

% ---- oracle baseline: signal structure from a MIL run, values from Z ----
h = [mdl '_MIL']; sltest.harness.load(mdl, h);
o = sim(Simulink.SimulationInput(h).setExternalInput(ds)); close_system(h, 0);
bl = o.yout;
assert(bl.numElements == Z.Count, '%d outputs vs %d oracles', bl.numElements, Z.Count);
for k = 1:bl.numElements
    el = bl.getElement(k); v = el.Values; z = Z(el.Name); d = v.Data;
    assert(numel(d) == numel(z), '%s: %d values vs oracle %d', el.Name, numel(d), numel(z));
    if isfi(d), d.int = reshape(z, size(d)); else, d = cast(reshape(z, size(d)), class(d)); end
    v.Data = d; el.Values = v; bl = bl.setElement(k, el);
end
blFile = fullfile(td,'signal_test_baseline.mat'); save(blFile,'bl'); addFile(proj, blFile);

% ---- "Signal" suite in toolkit_test.mldatx (recreated) ----
tf = sltest.testmanager.load(fullfile(td,'toolkit_test.mldatx'));
ts = getTestSuites(tf); old = ts(strcmp({ts.Name},'Signal')); if ~isempty(old), remove(old); end
ts = createTestSuite(tf,'Signal');
for mode = ["MIL","SIL"]
    tc = createTestCase(ts,'baseline',"Signal_" + mode);
    setProperty(tc,'Model',mdl,'HarnessOwner',mdl,'HarnessName',[mdl '_' char(mode)]);
    tin = addInput(tc, inFile); map(tin, 0);                    % 0 = map by block name
    bc = addBaselineCriteria(tc, blFile); bc.AbsTol = 0;
end
add_pil_case(ts, mdl, 'Signal_PIL', inFile, blFile);     % PIL board (pil_target), tag PIL
dflt = getTestCases(ts); dflt = dflt(~startsWith({dflt.Name},'Signal_')); for k = 1:numel(dflt), remove(dflt(k)); end
saveToFile(tf);
fprintf('%s: %d outputs, N=%d, %d resets\n', mdl, Z.Count, N, sum(Rr));

% ======================================================================
function add_out(mdl, src, nm, y)
add_block('simulink/Sinks/Out1',[mdl '/' nm],'Position',[560 y 590 y+14]);
h = add_line(mdl, src, [nm '/1']); set_param(h,'Name',nm);
end

function q = rnd(n, d)
% n/d rounded half away from zero (exact for integers n, d)
q = sign(n) .* floor((2*abs(n) + d) ./ (2*d));
end

function y = sat(x, lo, hi)
y = min(max(x, lo), hi);
end

function y = pt1(u, n, ic)
% x(k) = x(k-1) + u(k) - fix(x(k-1)/n), y = fix(x/n); x(0) = n * IC
x = n * ic; y = zeros(size(u));
for k = 1:numel(u), x = x + u(k) - fix(x / n); y(k) = fix(x / n); end
end

function y = ratelim(u, rise, fall, ic)
p = ic; y = zeros(size(u));
for k = 1:numel(u), p = p + min(max(u(k) - p, -fall), rise); y(k) = p; end
end

function y = movavg(u, n, ic)
w = [ic * ones(n,1); u]; y = zeros(size(u));
for k = 1:numel(u), y(k) = fix(sum(w(k+1:k+n)) / n); end
end

function y = lookup(u, bp, tb)
% clamp outside; inside: tb(k) + sign(dy) * round-half-up(|dy| * (u - bp(k)) / dx)
y = zeros(size(u));
for i = 1:numel(u)
    x = u(i);
    if x <= bp(1), y(i) = tb(1); continue; end
    if x >= bp(end), y(i) = tb(end); continue; end
    k = find(bp <= x, 1, 'last'); dx = bp(k+1) - bp(k); dy = tb(k+1) - tb(k);
    y(i) = tb(k) + sign(dy) * floor((2*abs(dy)*(x - bp(k)) + dx) / (2*dx));
end
end

function [y, fault] = rangechk(u, lo, hi, subst)
fault = u < lo | u > hi; y = u; y(fault) = subst;
end

function fault = gradchk(u, maxd)
fault = [false; abs(diff(u)) > maxd];
end

function y = pictl(e, r, kp, ki, ymin, ymax)
% P = round(e*kp), A = sat(A + e*ki(1)) in units of 1/ki(2), A = 0 on reset, I = round(A/ki(2))
A = 0; y = zeros(size(e));
for k = 1:numel(e)
    if r(k), A = 0; else, A = min(max(A + e(k)*ki(1), ymin*ki(2)), ymax*ki(2)); end
    y(k) = min(max(rnd(e(k)*kp(1), kp(2)) + rnd(A, ki(2)), ymin), ymax);
end
end

function y = limint(u, r, kk, lo, hi, ic)
A = ic * kk(2); y = zeros(size(u));
for k = 1:numel(u)
    if r(k), A = ic * kk(2); else, A = min(max(A + u(k)*kk(1), lo*kk(2)), hi*kk(2)); end
    y(k) = rnd(A, kk(2));
end
end
