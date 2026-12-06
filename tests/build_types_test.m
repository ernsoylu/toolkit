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
% Test each distinct scaling once: unit families (LenScal, UScal, ...) are aliases of the
% same fixdt as NumScal/IntScal, so their arithmetic is identical. types_test_check
% verifies every dictionary type maps onto a tested scaling.
key = cellfun(@types_test_key, nts, 'UniformOutput', false);
[~, ord] = sort(~(startsWith(types(:),"NumScal") | startsWith(types(:),"IntScal")));  % prefer generic names
[~, first] = unique(key(ord), 'stable'); rep = ord(first);
allTypes = types; allNts = nts; types = types(rep); nts = nts(rep);
dd = Simulink.data.dictionary.open('externs.sldd'); s = getSection(dd,'Design Data');
e = find(s, '-value', '-class', 'Simulink.Parameter'); exts = string({e.Name});
extVals = arrayfun(@getValue, e, 'UniformOutput', false); close(dd);
dd = Simulink.data.dictionary.open('enums.sldd'); s = getSection(dd,'Design Data');
e = find(s); enums = string({e.Name}); enumDefs = arrayfun(@getValue, e, 'UniformOutput', false); close(dd);

% ---- cross-family cases: z = x op y with operands and result in different scalings ----
% Physics and unit conversions; y is a type (Inport) or an externs.sldd constant.
% Checked bit-exact against mixed_test_oracle (rounding ops: either way on exact .5 ties).
mixc = { % name    op      x type                  y type / constant     z type
    'P_UI'   'mul'   'UScal0p01_s16'         'CurScal0p01_s16'     'PowScal0p1_s32'    % W = V*A
    'P_UIx'  'mulx'  'UScal0p01_s16'         'CurScal0p01_s16'     'PowScal0p1_s32'
    'E_Pt'   'mul'   'kPowScal0p01_s16'      'TimeScal0p01_u16'    'kEScal0p01_s32'    % kJ = kW*s
    'Q_It'   'mul'   'CurScal0p01_s16'       'TimeScal0p001_u16'   'ChgScal0p001_s32'  % C = A*s
    's_vt'   'mulx'  'VelScal0p01_s16'       'TimeScal0p01_u16'    'LenScal0p001_s32'  % m = m/s*s
    'I_UR'   'div'   'UScal0p01_s16'         'ResScal0p001_u16'    'CurScal0p01_s16'   % A = V/Ohm
    'L_add'  'add'   'LenScal0p001_s16'      'LenScal0p01_s16'     'LenScal0p01_s16'   % mixed steps
    'v_kmh'  'mulx'  'kmhVelScal0p01_s16'    'KMH2MS'              'VelScal0p01_s16'
    'w_rpm'  'mulx'  'rpmScal0p1_s16'        'RPM2RADS'            'AngVelScal0p01_s16'
    'E_Wh'   'mul'   'WhEScal0p01_s16'       'WH2J'                'EScal0p1_s32'
    'Q_Ah'   'mul'   'AhChgScal0p01_s16'     'AH2C'                'ChgScal0p1_s32'
    'T_K'    'add'   'TempScal0p01_s16'      'DEGC2K'              'AbsTempScal0p01_u16'
    'T_C'    'sub'   'AbsTempScal0p01_u16'   'DEGC2K'              'TempScal0p01_s16'};
ntOf  = @(n) allNts{allTypes == n};
isExt = @(n) any(exts == n);
extOf = @(n) extVals{exts == n};
dig   = @(nt) round(-log10(nt.Slope));                % decimal digits of the step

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
    blk = struct('add',"simulink/Math Operations/Add",'sub',"simulink/Math Operations/Subtract", ...
                 'mul',"simulink/Math Operations/Product",'div',"simulink/Math Operations/Divide", ...
                 'neg',"simulink/Math Operations/Unary Minus",'abs',"simulink/Math Operations/Abs");
    for op = ops
        b = [sub '/' char(op) '_op'];
        if op == "mulx"
            % x*y into a double-width type with slope q^2 (exact, no rounding),
            % then one Nearest+Saturate conversion to T -> correctly rounded result.
            % ponytail: written as a decimal literal so the slope is exactly 10^-2k
            wide = sprintf('fixdt(%d,%d,1e-%d,0)', signed, min(2*nt.WordLength,64), 2*round(-log10(nt.Slope)));
            add_block(blk.mul, [b '_prod'], 'OutDataTypeStr', wide, 'RndMeth','Nearest','SaturateOnIntegerOverflow','on');
            add_block('simulink/Signal Attributes/Data Type Conversion', b, 'OutDataTypeStr',T, ...
                'RndMeth','Nearest','SaturateOnIntegerOverflow','on');
            add_line(sub,'x/1',[char(op) '_op_prod/1']); add_line(sub,'y/1',[char(op) '_op_prod/2']);
            add_line(sub,[char(op) '_op_prod/1'],[char(op) '_op/1']);
            add_block('simulink/Sinks/Out1',[sub '/' char(op)]);
            add_line(sub,[char(op) '_op/1'],[char(op) '/1']);
            continue
        end
        add_block(blk.(op), b, 'SaturateOnIntegerOverflow','on');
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

% enums: last enumeral of each type -> outport (generated into enums.h, value checked)
yN = yE + numel(exts)*40 + 40;
for k = 1:numel(enums)
    lit = enumDefs{k}.Enumerals(end).Name; nm = sprintf('enum_%s_%s', enums(k), lit); y = yN + (k-1)*40;
    add_block('simulink/Sources/Constant',[mdl '/c_' nm],'Value',sprintf('%s.%s',enums(k),lit), ...
        'OutDataTypeStr',['Enum: ' char(enums(k))],'SampleTime',num2str(Ts),'Position',[50 y 150 y+20]);
    add_block('simulink/Sinks/Out1',[mdl '/' nm],'Position',[250 y+3 280 y+17]);
    h = add_line(mdl,['c_' nm '/1'],[nm '/1']); set_param(h,'Name',nm);
end

% cross-family subsystems: mix_<name> with inputs mix_<name>_x (+ _y unless y is a constant)
yM = yN + numel(enums)*40 + 100;
for k = 1:size(mixc,1)
    [nm, op, xT, yS, zT] = mixc{k,:}; nm = ['mix_' nm];
    ntx = ntOf(xT); if isExt(yS), nty = ntOf(string(extOf(yS).DataType)); else, nty = ntOf(yS); end
    x0 = 50 + mod(k-1,5)*520; y0 = yM + floor((k-1)/5)*120; sub = [mdl '/' nm '_sys'];
    add_block('simulink/Ports & Subsystems/Subsystem', sub, 'Position',[x0+170 y0 x0+330 y0+50]);
    delete_line(sub,'In1/1','Out1/1'); delete_block([sub '/In1']); delete_block([sub '/Out1']);
    add_block('simulink/Sources/In1',[sub '/x']); add_block('simulink/Sources/In1',[sub '/y']);
    add_block('simulink/Sinks/Out1',[sub '/z']);
    if strcmp(op,'mulx')                          % exact wide product, then one Nearest conversion
        wide = sprintf('fixdt(%d,%d,1e-%d,0)', strcmp(ntx.Signedness,'Signed') || strcmp(nty.Signedness,'Signed'), ...
            min(ntx.WordLength+nty.WordLength,64), dig(ntx)+dig(nty));
        add_block(blk.mul,[sub '/prod'],'OutDataTypeStr',wide,'RndMeth','Nearest','SaturateOnIntegerOverflow','on');
        add_block('simulink/Signal Attributes/Data Type Conversion',[sub '/op'],'OutDataTypeStr',zT, ...
            'RndMeth','Nearest','SaturateOnIntegerOverflow','on');
        add_line(sub,'x/1','prod/1'); add_line(sub,'y/1','prod/2'); add_line(sub,'prod/1','op/1');
    else
        rnd = 'Nearest'; if strcmp(op,'mul'), rnd = 'Simplest'; end
        add_block(blk.(op),[sub '/op'],'OutDataTypeStr',zT,'RndMeth',rnd,'SaturateOnIntegerOverflow','on');
        add_line(sub,'x/1','op/1'); add_line(sub,'y/1','op/2');
    end
    add_line(sub,'op/1','z/1'); Simulink.BlockDiagram.arrangeSystem(sub);
    add_block('simulink/Sources/In1',[mdl '/' nm '_x'],'OutDataTypeStr',xT,'SampleTime',num2str(Ts),'Position',[x0 y0 x0+30 y0+14]);
    if isExt(yS)
        add_block('simulink/Sources/Constant',[mdl '/' nm '_y'],'Value',yS, ...
            'OutDataTypeStr','Inherit: Inherit from ''Constant value''','SampleTime',num2str(Ts),'Position',[x0 y0+30 x0+100 y0+50]);
    else
        add_block('simulink/Sources/In1',[mdl '/' nm '_y'],'OutDataTypeStr',yS,'SampleTime',num2str(Ts),'Position',[x0 y0+30 x0+30 y0+44]);
    end
    add_line(mdl,[nm '_x/1'],[nm '_sys/1']); add_line(mdl,[nm '_y/1'],[nm '_sys/2']);
    add_block('simulink/Sinks/Out1',[mdl '/' nm],'Position',[x0+400 y0+18 x0+430 y0+32]);
    h = add_line(mdl,[nm '_sys/1'],[nm '/1']); set_param(h,'Name',nm);
end
save_system(mdl, f);
addFile(proj, f);

% ---- input: per type, edge-value cross product + full-range random + small random ----
rng(2026); t = (0:N-1)'*Ts;
ds = Simulink.SimulationData.Dataset;
addIn = @(ds, v, nt, nm) ds.addElement(timeseries(reinterpretcast( ...
    fi(v, numerictype(nt.Signed,nt.WordLength,0)), nt), t, 'Name',nm), nm);
for k = 1:numel(types)
    T = char(types(k)); nt = numerictype(nts{k});
    [X, Y] = test_pairs(nt, nt, N);
    ds = addIn(ds, X, nt, [T '_x']); ds = addIn(ds, Y, nt, [T '_y']);
end
mix = struct('name',{},'Z',{},'Zt',{});              % cross-family oracle values
for k = 1:size(mixc,1)
    [nm, op, xT, yS, zT] = mixc{k,:}; nm = ['mix_' nm];
    ntx = numerictype(ntOf(xT)); ntz = numerictype(ntOf(zT));
    % Dataset elements are mapped to inports by position: add _x before _y (port order)
    if isExt(yS)
        p = extOf(yS); nty = numerictype(ntOf(string(p.DataType)));
        [X, ~] = test_pairs(ntx, ntx, N);
        Y = repmat(int64(storedInteger(fi(p.Value, nty, 'RoundingMethod','Nearest'))), N, 1);
        ds = addIn(ds, X, ntx, [nm '_x']);
    else
        nty = numerictype(ntOf(yS)); [X, Y] = test_pairs(ntx, nty, N);
        ds = addIn(ds, X, ntx, [nm '_x']); ds = addIn(ds, Y, nty, [nm '_y']);
    end
    lo = int64(storedInteger(lowerbound(fi(0,ntz)))); hi = int64(storedInteger(upperbound(fi(0,ntz))));
    [Z, Zt] = mixed_test_oracle(op, int64(X), int64(Y), dig(ntx), dig(nty), dig(ntz), lo, hi);
    mix(end+1) = struct('name',string(nm),'Z',Z,'Zt',Zt); %#ok<SAGROW>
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
bl = o.yout; blFile = fullfile(td,'toolkit_types_test_oracle.mat'); save(blFile,'bl','mix');
make_types_oracle_baseline(blFile, inFile);

% ---- re-map DataTypes test inputs: the stored mapping goes stale when inports change ----
tf = sltest.testmanager.load(fullfile(td,'toolkit_test.mldatx'));
ts = getTestSuites(tf); ts = ts(strcmp({ts.Name},'DataTypes')); tcs = getTestCases(ts);
for k = 1:numel(tcs), tin = getInputs(tcs(k)); map(tin(1), 0); end   % 0 = map by block name
% ---- DataTypes_PIL (tag PIL): every type, 32-bit decimal multiply, division, cross-family cases
% on the target board against the same stored-integer oracle (configuration as add_pil_case)
old = tcs(strcmp({tcs.Name}, 'DataTypes_PIL')); if ~isempty(old), remove(old); end
if ~isempty(getConfigSet(mdl, 'ToolkitERT_PIL')), detachConfigSet(mdl, 'ToolkitERT_PIL'); end
cs = copy(getConfigSet(mdl, 'ToolkitERT')); cs.Name = 'ToolkitERT_PIL'; set_param(cs, 'PortableWordSizes', 'off');
attachConfigSet(mdl, cs, true); save_system(mdl);
mil = tcs(strcmp({tcs.Name}, 'MIL_vs_oracle'));
tc = createTestCase(ts, 'simulation', 'DataTypes_PIL');
setProperty(tc, 'Model', mdl, 'SimulationMode', 'Processor-in-the-Loop (PIL)', ...
    'ConfigSetOverrideSetting', 2, 'ConfigSetName', 'ToolkitERT_PIL', ...
    'PreloadCallback', sprintf('pil_target(''check'', ''%s'');', mdl), 'CleanupCallback', ...
    ['Simulink.fileGenControl(''set'', ''CacheFolder'', fullfile(char(currentProject().RootFolder), ''work'', ''cache''), ' ...
     '''CodeGenFolder'', fullfile(char(currentProject().RootFolder), ''work'', ''codegen''), ''createDir'', true);']);
tc.Tags = 'PIL';
tin = addInput(tc, inFile); map(tin, 0);
cc = getCustomCriteria(tc); cc.Enabled = true; cc.Callback = getCustomCriteria(mil).Callback;
saveToFile(tf);

fprintf('%s: %d types, %d externs, %d enums, %d cross-family cases, %d inports, %d outports, N=%d\n', mdl, ...
    numel(types), numel(exts), numel(enums), size(mixc,1), ...
    numel(find_system(mdl,'SearchDepth',1,'BlockType','Inport')), numel(find_system(mdl,'SearchDepth',1,'BlockType','Outport')), N);

function [X, Y] = test_pairs(ntx, nty, N)
% N (x, y) stored-integer pairs: edge-value cross product + full-range random + small random
[evx, rx, sx] = edge_values(ntx); [evy, ry, sy] = edge_values(nty);
[EX, EY] = meshgrid(evx, evy); EX = EX(:); EY = EY(:);
nR = round((N-numel(EX))/2); nS = N-numel(EX)-nR;
X = [EX; randi(rx,nR,1); randi(sx,nS,1)];
Y = [EY; randi(ry,nR,1); randi(sy,nS,1)];
end

function [ev, full, small] = edge_values(nt)
% min/max/0/+-1 LSB/+-1.0 and +-sqrt(max) (|x*y| near the overflow boundary)
D  = round(1/nt.Slope);
lo = double(storedInteger(lowerbound(fi(0,nt)))); hi = double(storedInteger(upperbound(fi(0,nt))));
sq = floor(sqrt(hi*D));
ev = unique([lo lo+1 -D -1 0 1 D hi-1 hi sq -sq]); ev = ev(ev>=lo & ev<=hi);
full = [lo hi]; small = [max(lo,-sq) sq];
end
