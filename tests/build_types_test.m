%BUILD_TYPES_TEST Build toolkit_types_test.slx: closed arithmetic for every type in
% datatypes.sldd + all extern constants, the MAT input file, and MIL/SIL harnesses.
% Re-run to regenerate from the dictionary (deletes and recreates the model).

proj = currentProject; td = fullfile(char(proj.RootFolder),'tests');
mdl  = 'toolkit_types_test';
N    = 256;  Ts = 0.01;

% ---- types and externs from the dictionaries ----
dd = Simulink.data.dictionary.open('datatypes.sldd'); s = getSection(dd,'Design Data');
e = find(s); types = string({e.Name}); nts = arrayfun(@(x) getValue(x), e, 'UniformOutput', false);
close(dd);
dd = Simulink.data.dictionary.open('externs.sldd'); s = getSection(dd,'Design Data');
e = find(s, '-value', '-class', 'Simulink.Parameter'); exts = string({e.Name}); close(dd);

% ---- model ----
if bdIsLoaded(mdl), close_system(mdl,0); end
f = fullfile(td,[mdl '.slx']); if isfile(f), delete(f); end
new_system(mdl);
set_param(mdl,'DataDictionary','toolkit_test.sldd');
load_system('toolkit_test');
cs = copy(getActiveConfigSet('toolkit_test')); cs.Name = 'ToolkitERT';
attachConfigSet(mdl, cs, true); setActiveConfigSet(mdl, cs.Name);
set_param(mdl,'SolverType','Fixed-step','Solver','FixedStepDiscrete','FixedStep',num2str(Ts), ...
    'SolverMode','SingleTasking','SampleTimeConstraint','Unconstrained','StopTime',num2str((N-1)*Ts));
set_param(mdl,'IntegerSaturationMsg','none');   % inputs saturate on purpose (edge-value tests)

for k = 1:numel(types)
    T = char(types(k)); nt = nts{k};
    signed = strcmp(nt.Signedness,'Signed');
    ops = ["add","sub","mul","div"];
    if nt.Slope ~= 1, ops = [ops "mulx"]; end     % decimal scaling: exact-product pattern
    if signed, ops = [ops "neg" "abs"]; end
    c = mod(k-1,5); r = floor((k-1)/5); x0 = 50 + c*520; y0 = 50 + r*260;

    sub = [mdl '/' T];
    add_block('simulink/Ports & Subsystems/Subsystem', sub, 'Position',[x0+130 y0 x0+290 y0+30*numel(ops)]);
    delete_line(sub,'In1/1','Out1/1'); delete_block([sub '/In1']); delete_block([sub '/Out1']);
    add_block('simulink/Sources/In1',[sub '/x']); add_block('simulink/Sources/In1',[sub '/y']);
    lib = struct('add',"simulink/Math Operations/Add",'sub',"simulink/Math Operations/Subtract", ...
                 'mul',"simulink/Math Operations/Product",'div',"simulink/Math Operations/Divide", ...
                 'neg',"simulink/Math Operations/Unary Minus",'abs',"simulink/Math Operations/Abs");
    for op = ops
        b = [sub '/' char(op) '_op'];
        if op == "mulx"
            % x*y into a double-width type with slope q^2 (exact, no rounding),
            % then one Nearest+Saturate conversion to T -> correctly rounded result.
            % ponytail: written as a decimal literal so the slope is exactly 10^-2k
            wide = sprintf('fixdt(%d,%d,1e-%d,0)', signed, min(2*nt.WordLength,64), 2*round(-log10(nt.Slope)));
            add_block(lib.mul, [b '_prod'], 'OutDataTypeStr', wide, 'RndMeth','Nearest','SaturateOnIntegerOverflow','on');
            add_block('simulink/Signal Attributes/Data Type Conversion', b, 'OutDataTypeStr',T, ...
                'RndMeth','Nearest','SaturateOnIntegerOverflow','on');
            add_line(sub,'x/1',[char(op) '_op_prod/1']); add_line(sub,'y/1',[char(op) '_op_prod/2']);
            add_line(sub,[char(op) '_op_prod/1'],[char(op) '_op/1']);
            add_block('simulink/Sinks/Out1',[sub '/' char(op)]);
            add_line(sub,[char(op) '_op/1'],[char(op) '/1']);
            continue
        end
        add_block(lib.(op), b, 'SaturateOnIntegerOverflow','on');
        if ismember(op,["add","sub","mul","div"])
            % mul: Simplest -> exact C division trunc(x*y/10^n), error < 1 LSB, cheapest code.
            % (Nearest on a single Product block is only approximated: up to 1.5 LSB.)
            rnd = 'Nearest'; if op == "mul", rnd = 'Simplest'; end
            set_param(b,'OutDataTypeStr',T,'RndMeth',rnd);
            add_line(sub,'x/1',[char(op) '_op/1']); add_line(sub,'y/1',[char(op) '_op/2']);
        else
            add_line(sub,'x/1',[char(op) '_op/1']);
        end
        add_block('simulink/Sinks/Out1',[sub '/' char(op)]);
        add_line(sub,[char(op) '_op/1'],[char(op) '/1']);
    end
    Simulink.BlockDiagram.arrangeSystem(sub);

    for p = ["x","y"]
        nm = [T '_' char(p)]; pi_ = find(["x","y"]==p);
        add_block('simulink/Sources/In1',[mdl '/' nm],'OutDataTypeStr',T,'SampleTime',num2str(Ts), ...
            'Position',[x0 y0+(pi_-1)*40 x0+30 y0+(pi_-1)*40+14]);
        add_line(mdl,[nm '/1'],[T '/' num2str(pi_)]);
    end
    for j = 1:numel(ops)
        nm = [T '_' char(ops(j))];
        add_block('simulink/Sinks/Out1',[mdl '/' nm],'Position',[x0+380 y0+(j-1)*30 x0+410 y0+(j-1)*30+14]);
        h = add_line(mdl,[T '/' num2str(j)],[nm '/1']); set_param(h,'Name',nm);
    end
end

% externs: each constant -> outport (proves it is generated, declared and correct)
yE = 50 + ceil(numel(types)/5)*260;
for k = 1:numel(exts)
    nm = char(exts(k)); y = yE + (k-1)*40;
    add_block('simulink/Sources/Constant',[mdl '/c_' nm],'Value',nm, ...
        'OutDataTypeStr','Inherit: Inherit from ''Constant value''','SampleTime',num2str(Ts),'Position',[50 y 150 y+20]);
    add_block('simulink/Sinks/Out1',[mdl '/ext_' nm],'Position',[250 y+3 280 y+17]);
    h = add_line(mdl,['c_' nm '/1'],['ext_' nm '/1']); set_param(h,'Name',['ext_' nm]);
end
save_system(mdl, f);
addFile(proj, f);

% ---- input: per type, edge-value cross product + full-range random + small random ----
rng(2026); t = (0:N-1)'*Ts;
ds = Simulink.SimulationData.Dataset;
for k = 1:numel(types)
    T = char(types(k)); nt = numerictype(nts{k});
    D  = round(1/nt.Slope);
    lo = double(storedInteger(lowerbound(fi(0,nt)))); hi = double(storedInteger(upperbound(fi(0,nt))));
    sq = floor(sqrt(hi*D));                             % |x*y| ~ max boundary for mul
    ev = unique([lo lo+1 -D -1 0 1 D hi-1 hi sq -sq]); ev = ev(ev>=lo & ev<=hi);
    [EX,EY] = meshgrid(ev,ev); EX = EX(:); EY = EY(:);
    nR = round((N-numel(EX))/2); nS = N-numel(EX)-nR;
    X = [EX; randi([lo hi],nR,1); randi([max(lo,-sq) sq],nS,1)];
    Y = [EY; randi([lo hi],nR,1); randi([max(lo,-sq) sq],nS,1)];
    for p = ["x","y"]
        if p=="x", v = X; else, v = Y; end
        ds = ds.addElement(timeseries(reinterpretcast(fi(v, numerictype(nt.Signed,nt.WordLength,0)), nt), t, ...
            'Name',[T '_' char(p)]), [T '_' char(p)]);
    end
end
inFile = fullfile(td,'toolkit_types_test_input.mat'); save(inFile,'ds'); addFile(proj, inFile);

% ---- harnesses ----
sltest.harness.create(mdl,'Name',[mdl '_MIL'],'Source','Inport','Sink','Outport','Description','MIL harness');
sltest.harness.create(mdl,'Name',[mdl '_SIL'],'Source','Inport','Sink','Outport','VerificationMode','SIL', ...
    'Description','SIL harness (Model block in SIL mode)');
save_system(mdl);

% ---- oracle baseline: signal structure from a MIL run, values from types_test_oracle ----
h = [mdl '_MIL']; sltest.harness.load(mdl, h);
in = Simulink.SimulationInput(h); in = in.setExternalInput(ds);
o = sim(in); close_system(h, 0);
bl = o.yout; blFile = fullfile(td,'toolkit_types_test_oracle.mat'); save(blFile,'bl');
make_types_oracle_baseline(blFile, inFile);

% ---- re-map DataTypes test inputs: the stored mapping goes stale when inports change ----
tf = sltest.testmanager.load(fullfile(td,'toolkit_test.mldatx'));
ts = getTestSuites(tf); ts = ts(strcmp({ts.Name},'DataTypes')); tcs = getTestCases(ts);
for k = 1:numel(tcs), tin = getInputs(tcs(k)); map(tin(1), 0); end   % 0 = map by block name
saveToFile(tf);

fprintf('%s: %d types, %d externs, %d inports, %d outports, N=%d\n', mdl, numel(types), numel(exts), ...
    numel(find_system(mdl,'SearchDepth',1,'BlockType','Inport')), numel(find_system(mdl,'SearchDepth',1,'BlockType','Outport')), N);
