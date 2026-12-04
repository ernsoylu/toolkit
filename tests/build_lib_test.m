%BUILD_LIB_TEST Build lib_test.slx: every lib_logic.slx block (edge detectors with IC = 0/1,
% SR latch in all dominance/IC variants, Q_not shown and hidden; Hysteresis, FaultCounter and
% Toggle in two parameter sets each; RisingEdge, SRLatch and Counter with vector inputs; Counter (CU = u, CD = fault, R = Rst) with two presets, SampleHold
% (u = x, trig = Rst) with IC 0/7, ValueChange on x and on the held value, Vote2oo3 on u/S/R, Median3 on
% x / held / 20), the MAT input, MIL/SIL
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
for pv = [2 6]
    nm = sprintf('Counter_pv%d', pv);
    add_block('lib_logic/Counter', [mdl '/' nm], 'PV',num2str(pv), 'Position',[200 y0 300 y0+100]);
    add_line(mdl,'u/1',[nm '/1'],'autorouting','on'); add_line(mdl,'fault/1',[nm '/2'],'autorouting','on');
    add_line(mdl,'Rst/1',[nm '/3'],'autorouting','on');
    Q = false(N,1); CV = zeros(N,1,'uint16'); cv = 0; cup = false; cdp = false;
    for i = 1:N
        ru = u(i) && ~cup; rd = fault(i) && ~cdp; cup = u(i); cdp = fault(i);
        if Rst(i), cv = 0; elseif ru && ~rd, cv = min(cv + 1, 65535); elseif rd && ~ru, cv = max(cv - 1, 0); end
        CV(i) = cv; Q(i) = cv >= pv;
    end
    add_out(mdl, [nm '/1'], ['y_' nm '_Q'], y0+20); Z(['y_' nm '_Q']) = Q;
    add_out(mdl, [nm '/2'], ['y_' nm '_CV'], y0+60); Z(['y_' nm '_CV']) = CV;
    y0 = y0 + 130;
end
held = zeros(N,1,'int16');                                 % SampleHold_ic0 output (input of the next blocks)
for ic = [0 7]
    nm = sprintf('SampleHold_ic%d', ic);
    add_block('lib_logic/SampleHold', [mdl '/' nm], 'IC',num2str(ic), 'Position',[200 y0 300 y0+60]);
    add_line(mdl,'x/1',[nm '/1'],'autorouting','on'); add_line(mdl,'Rst/1',[nm '/2'],'autorouting','on');
    Y = zeros(N,1,'int16'); q = int16(ic);
    for i = 1:N, if Rst(i), q = x(i); end, Y(i) = q; end
    if ic == 0, held = Y; end
    add_out(mdl, [nm '/1'], ['y_' nm], y0+20); Z(['y_' nm]) = Y; y0 = y0 + 90;
end
vc = {'ValueChange_x', 'x/1', x, 0; 'ValueChange_held', 'SampleHold_ic0/1', held, 5};   % IC 5: change at t = 0
for k = 1:size(vc,1)
    [nm, src, v, ic] = vc{k,:};
    add_block('lib_logic/ValueChange', [mdl '/' nm], 'IC',num2str(ic), 'Position',[200 y0 300 y0+40]);
    add_line(mdl, src, [nm '/1'], 'autorouting','on');
    add_out(mdl, [nm '/1'], ['y_' nm], y0+13); Z(['y_' nm]) = v ~= [int16(ic); v(1:end-1)]; y0 = y0 + 70;
end
add_block('lib_logic/Vote2oo3', [mdl '/Vote2oo3'], 'Position',[200 y0 280 y0+86]);
for k = 1:3, add_line(mdl, [char(inNames(k)) '/1'], sprintf('Vote2oo3/%d', k), 'autorouting','on'); end
add_out(mdl, 'Vote2oo3/1', 'y_Vote2oo3', y0+36); Z('y_Vote2oo3') = (u & S) | (S & R) | (u & R); y0 = y0 + 110;
add_block('simulink/Sources/Constant', [mdl '/c20'], 'Value','20', 'OutDataTypeStr','IntScal_s16', ...
    'Position',[100 y0+60 140 y0+80]);
add_block('lib_logic/Median3', [mdl '/Median3'], 'Position',[200 y0 280 y0+86]);
add_line(mdl,'x/1','Median3/1','autorouting','on'); add_line(mdl,'SampleHold_ic0/1','Median3/2','autorouting','on');
add_line(mdl,'c20/1','Median3/3','autorouting','on');
add_out(mdl, 'Median3/1', 'y_Median3', y0+36); Z('y_Median3') = int16(median(double([x, held, 20*ones(N,1)]), 2));
y0 = y0 + 110;
% ---- vector inputs (element-wise): width 4 / 2 through Mux blocks, R of Counter scalar
mux(mdl, 'm_edge', {'u','S','R','fault'}, y0); add_block('lib_logic/RisingEdge', [mdl '/RisingEdge_vec'], 'Position',[300 y0 360 y0+30]);
add_line(mdl, 'm_edge/1', 'RisingEdge_vec/1', 'autorouting','on'); add_out(mdl, 'RisingEdge_vec/1', 'y_RisingEdge_vec', y0+8);
W = [u S R fault]; Z('y_RisingEdge_vec') = W & ~[false(1,4); W(1:end-1,:)]; y0 = y0 + 80;
mux(mdl, 'm_set', {'S','u'}, y0); mux(mdl, 'm_rst', {'R','fault'}, y0+50);
add_block('lib_logic/SRLatch', [mdl '/SRLatch_vec'], 'Position',[300 y0 380 y0+60]);
add_line(mdl, 'm_set/1', 'SRLatch_vec/1', 'autorouting','on'); add_line(mdl, 'm_rst/1', 'SRLatch_vec/2', 'autorouting','on');
Sv = [S u]; Rv = [R fault]; Q = false(N,2); q = false(1,2);
for i = 1:N, q = ~Rv(i,:) & (Sv(i,:) | q); Q(i,:) = q; end            % reset dominant, IC 0
add_out(mdl, 'SRLatch_vec/1', 'y_SRLatch_vec', y0+8); Z('y_SRLatch_vec') = Q; y0 = y0 + 110;
mux(mdl, 'm_cu', {'u','S'}, y0); mux(mdl, 'm_cd', {'fault','R'}, y0+50);
add_block('lib_logic/Counter', [mdl '/Counter_vec'], 'PV','3', 'Position',[300 y0 400 y0+100]);
add_line(mdl, 'm_cu/1', 'Counter_vec/1', 'autorouting','on'); add_line(mdl, 'm_cd/1', 'Counter_vec/2', 'autorouting','on');
add_line(mdl, 'Rst/1', 'Counter_vec/3', 'autorouting','on');
CU = [u S]; CD = [fault R]; CV = zeros(N,2,'uint16'); cv = [0 0]; pu = [false false]; pd = pu;
for i = 1:N
    ru = CU(i,:) & ~pu; rd = CD(i,:) & ~pd; pu = CU(i,:); pd = CD(i,:);
    cv = cv + (ru & ~rd) - (rd & ~ru); cv = max(cv, 0); if Rst(i), cv = [0 0]; end
    CV(i,:) = cv;
end
add_out(mdl, 'Counter_vec/1', 'y_Counter_vec_Q', y0+20); Z('y_Counter_vec_Q') = CV >= 3;
add_out(mdl, 'Counter_vec/2', 'y_Counter_vec_CV', y0+60); Z('y_Counter_vec_CV') = CV;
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
    el = bl.getElement(k); v = el.Values; z = Z(el.Name);
    if ndims(v.Data) == 3, z = permute(z, [2 3 1]); end         % vector outputs may log as w x 1 x N
    v.Data = cast(reshape(z, size(v.Data)), class(v.Data)); el.Values = v; bl = bl.setElement(k, el);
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

function mux(mdl, nm, srcs, y)
add_block('simulink/Signal Routing/Mux', [mdl '/' nm], 'Inputs', num2str(numel(srcs)), 'Position', [220 y 225 y+40]);
for k = 1:numel(srcs), add_line(mdl, [srcs{k} '/1'], sprintf('%s/%d', nm, k), 'autorouting','on'); end
end

function add_out(mdl, src, nm, y)
add_block('simulink/Sinks/Out1',[mdl '/' nm],'Position',[400 y 430 y+14]);
h = add_line(mdl, src, [nm '/1']); set_param(h,'Name',nm);
end
