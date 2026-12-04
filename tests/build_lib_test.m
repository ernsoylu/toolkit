%BUILD_LIB_TEST Build lib_test.slx: every lib_logic.slx block (edge detectors with IC = 0/1,
% SR latch in all dominance/IC variants, Q_not shown and hidden; Hysteresis, FaultCounter and
% Toggle in two parameter sets each), the MAT input, MIL/SIL
% harnesses, the oracle baseline and the "Library" test suite in toolkit_test.mldatx.
% Re-run after changing a block (deletes and recreates everything).
% Oracles are written from the block definitions in MATLAB, not taken from simulation.

proj = currentProject; td = fullfile(char(proj.RootFolder),'tests');
mdl  = 'lib_test'; Ts = 0.01; N = 256;
edges = ["RisingEdge","FallingEdge","Edge"];
latches = { % instance        Dominance          IC  ShowQnot
    'SRLatch_set_ic0'   'Set dominant'     0   'on'
    'SRLatch_set_ic1'   'Set dominant'     1   'on'
    'SRLatch_reset_ic0' 'Reset dominant'   0   'on'
    'SRLatch_reset_ic1' 'Reset dominant'   1   'off'};   % Q_not hidden: one output only

% ---- inputs. u: starts high (IC matters), 1-step pulses/gaps, long high/low, toggling.
% S/R: starts with S = R = 1 (dominance from IC), then set/reset/hold/both from Q = 0
% and Q = 1, then random: every (S, R, Q(k-1)) combination appears many times.
u  = [1 1 0 0 1 0 1 0 0 0 1 1 1 0 1 1 0 0 0 1 0 1 0 1 0 1 1 0]';
SR = [1 1; 0 0; 1 0; 0 0; 1 1; 0 0; 0 1; 0 0; 1 1; 1 0; 1 1; 0 1; 1 1; 0 0; 1 0; 1 0; 0 1; 0 1; 0 0];
rng(2026); u = logical([u; randi([0 1], N-numel(u), 1)]);
SR = logical([SR; randi([0 1], N-size(SR,1), 2)]); S = SR(:,1); R = SR(:,2);
% x (int16): hits the thresholds exactly (100 / -50 and their neighbours), then random jumps
% across both, so y holds between them. fault: bursts of 1..12 steps (counters reach Max and
% heal). Rst: sparse resets (Toggle mostly toggles)
x = int16([0 100 101 100 0 -50 -51 -50 0 101 -50 -51 100 101]');
x = [x; int16(randi([-120 170], N-numel(x), 1))];
fault = false(0,1); v = true;
while numel(fault) < N, fault = [fault; repmat(v, randi([1 12]), 1)]; v = ~v; end   %#ok<AGROW>
fault = fault(1:N); Rst = rand(N,1) < 0.06; Rst(1:10) = false;     % no reset at first: IC visible
hyst = {'Hysteresis_ic0' 100 -50 0; 'Hysteresis_ic1' 100 -50 1};      % On, Off, IC
fc = {'FaultCounter_a' 3 1 12 0; 'FaultCounter_b' 1 2 5 2};           % Inc, Dec, Max, Heal
t = (0:N-1)'*Ts;

% ---- model ----
if bdIsLoaded(mdl), close_system(mdl,0); end
f = fullfile(td,[mdl '.slx']); if isfile(f), delete(f); end
new_system(mdl); set_param(mdl,'DataDictionary','toolkit_test.sldd');
load_system('toolkit_test'); load_system('lib_logic');
cs = copy(getActiveConfigSet('toolkit_test')); cs.Name = 'ToolkitERT';
attachConfigSet(mdl, cs, true); setActiveConfigSet(mdl, cs.Name);
set_param(cs,'IntegerOverflowMsg','error','IntegerSaturationMsg','error');   % library blocks must not overflow/saturate (toolkit_test allows both: corner-case tests)
set_param(mdl,'StopTime',num2str((N-1)*Ts));
inNames = ["u","S","R","x","fault","Rst"];                % port order = Dataset order
inTypes = ["boolean","boolean","boolean","IntScal_s16","boolean","boolean"];
for k = 1:numel(inNames)
    add_block('simulink/Sources/In1',[mdl '/' char(inNames(k))],'OutDataTypeStr',char(inTypes(k)), ...
        'SampleTime',num2str(Ts),'Position',[50 100*k 80 100*k+14]);
end
Z = containers.Map();                                      % outport name -> expected data
y0 = 50;
for b = edges
    for ic = [0 1]
        nm = sprintf('%s_ic%d', b, ic);
        add_block("lib_logic/" + b, [mdl '/' nm], 'IC', num2str(ic), 'Position',[200 y0 260 y0+30]);
        add_line(mdl,'u/1',[nm '/1'],'autorouting','on');
        add_out(mdl, [nm '/1'], ['y_' nm], y0+8);
        prev = [logical(ic); u(1:end-1)];
        switch b
            case "RisingEdge",  Z(['y_' nm]) = u & ~prev;
            case "FallingEdge", Z(['y_' nm]) = ~u & prev;
            case "Edge",        Z(['y_' nm]) = xor(u, prev);
        end
        y0 = y0 + 60;
    end
end
for k = 1:size(latches,1)
    [nm, dom, ic, qn] = latches{k,:};
    add_block('lib_logic/SRLatch', [mdl '/' nm], 'Dominance',dom, 'IC',num2str(ic), 'ShowQnot',qn, ...
        'Position',[200 y0 280 y0+50]);
    add_line(mdl,'S/1',[nm '/1'],'autorouting','on'); add_line(mdl,'R/1',[nm '/2'],'autorouting','on');
    Q = false(N,1); q = logical(ic);
    for i = 1:N
        if strcmp(dom,'Set dominant'), q = S(i) || (q && ~R(i)); else, q = ~R(i) && (S(i) || q); end
        Q(i) = q;
    end
    add_out(mdl, [nm '/1'], ['y_' nm '_Q'], y0+8); Z(['y_' nm '_Q']) = Q;
    if strcmp(qn,'on'), add_out(mdl, [nm '/2'], ['y_' nm '_Qnot'], y0+30); Z(['y_' nm '_Qnot']) = ~Q; end
    y0 = y0 + 80;
end
for k = 1:size(hyst,1)
    [nm, on, off, ic] = hyst{k,:};
    add_block('lib_logic/Hysteresis', [mdl '/' nm], 'On',num2str(on), 'Off',num2str(off), 'IC',num2str(ic), ...
        'Position',[200 y0 300 y0+60]);
    add_line(mdl,'x/1',[nm '/1'],'autorouting','on');
    Y = false(N,1); q = logical(ic);
    for i = 1:N, q = x(i) > on || (q && x(i) >= off); Y(i) = q; end
    add_out(mdl, [nm '/1'], ['y_' nm], y0+20); Z(['y_' nm]) = Y; y0 = y0 + 90;
end
for k = 1:size(fc,1)
    [nm, inc, dec, mx, heal] = fc{k,:};
    add_block('lib_logic/FaultCounter', [mdl '/' nm], 'Inc',num2str(inc), 'Dec',num2str(dec), 'Max',num2str(mx), ...
        'Heal',num2str(heal), 'Position',[200 y0 320 y0+60]);
    add_line(mdl,'fault/1',[nm '/1'],'autorouting','on');
    F = false(N,1); C = zeros(N,1,'uint16'); c = 0; q = false;
    for i = 1:N
        if fault(i), c = min(c + inc, mx); else, c = max(c - dec, 0); end
        if c >= mx, q = true; elseif c <= heal, q = false; end
        F(i) = q; C(i) = c;
    end
    add_out(mdl, [nm '/1'], ['y_' nm '_Failed'], y0+10); Z(['y_' nm '_Failed']) = F;
    add_out(mdl, [nm '/2'], ['y_' nm '_cnt'], y0+40); Z(['y_' nm '_cnt']) = C;
    y0 = y0 + 90;
end
for ic = [0 1]
    nm = sprintf('Toggle_ic%d', ic);
    add_block('lib_logic/Toggle', [mdl '/' nm], 'IC',num2str(ic), 'Position',[200 y0 300 y0+76]);
    add_line(mdl,'u/1',[nm '/1'],'autorouting','on'); add_line(mdl,'Rst/1',[nm '/2'],'autorouting','on');
    Q = false(N,1); q = logical(ic); tp = false;
    for i = 1:N, q = xor(q, u(i) && ~tp) && ~Rst(i); tp = u(i); Q(i) = q; end
    add_out(mdl, [nm '/1'], ['y_' nm], y0+30); Z(['y_' nm]) = Q; y0 = y0 + 100;
end
save_system(mdl, f); addFile(proj, f);

ds = Simulink.SimulationData.Dataset;
for v = {u, S, R, x, fault, Rst; 'u','S','R','x','fault','Rst'}, ds = ds.addElement(timeseries(v{1}, t, 'Name',v{2}), v{2}); end
inFile = fullfile(td,'lib_test_input.mat'); save(inFile,'ds'); addFile(proj, inFile);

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
    el = bl.getElement(k); v = el.Values; v.Data = cast(Z(el.Name), class(v.Data)); el.Values = v; bl = bl.setElement(k, el);
end
blFile = fullfile(td,'lib_test_baseline.mat'); save(blFile,'bl'); addFile(proj, blFile);

% ---- "Library" suite in toolkit_test.mldatx (recreated) ----
tf = sltest.testmanager.load(fullfile(td,'toolkit_test.mldatx'));
ts = getTestSuites(tf); old = ts(strcmp({ts.Name},'Library')); if ~isempty(old), remove(old); end
ts = createTestSuite(tf,'Library');
for mode = ["MIL","SIL"]
    tc = createTestCase(ts,'baseline',"Lib_" + mode);
    setProperty(tc,'Model',mdl,'HarnessOwner',mdl,'HarnessName',[mdl '_' char(mode)]);
    tin = addInput(tc, inFile); map(tin, 0);                    % 0 = map by block name
    bc = addBaselineCriteria(tc, blFile); bc.AbsTol = 0;
end
add_pil_case(ts, mdl, 'Lib_PIL', inFile, blFile);       % RP2040 board, tag PIL
dflt = getTestCases(ts); dflt = dflt(~startsWith({dflt.Name},'Lib_')); for k = 1:numel(dflt), remove(dflt(k)); end
saveToFile(tf);

fprintf('%s: %d outputs, N=%d, %d rising / %d falling edges in u, %d resets\n', mdl, Z.Count, N, ...
    sum(u & ~[0; u(1:end-1)]), sum(~u & [0; u(1:end-1)]), sum(Rst));

function add_out(mdl, src, nm, y)
add_block('simulink/Sinks/Out1',[mdl '/' nm],'Position',[400 y 430 y+14]);
h = add_line(mdl, src, [nm '/1']); set_param(h,'Name',nm);
end
