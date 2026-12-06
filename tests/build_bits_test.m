%BUILD_BITS_TEST Build bits_test.slx: every lib_bits / lib_can block in several
% configurations, a pack -> unpack round trip, the MAT input, MIL/SIL harnesses, the
% oracle baseline and the "Bits" test suite in toolkit_test.mldatx.
% Re-run after changing a lib_bits or lib_can block (deletes and recreates everything).
% Inputs: all 0, all 1, walking 1, walking 0, alternating bits, then random values.
% The oracle is int64 / uint64 integer math written from the block definitions, bit by bit
% (CAN: little-endian bit numbering for Intel, a big-endian bit stream for Motorola), not
% from the blocks' mask-and-shift method and not from simulation.

proj = currentProject; td = fullfile(char(proj.RootFolder),'tests');
mdl = 'bits_test'; Ts = 0.01; N = 160;
rng(2026);
W32 = pat(32, N); W16 = pat(16, N); W8 = pat(8, N);
BITS = logical(bitget(repmat(W32,1,32), repmat(1:32, N, 1)));    % bits(:,k+1) = bit k
B8 = [W8, pat(8,N,1), pat(8,N,2), pat(8,N,3)];                     % 4 bytes per step
H16 = [W16, pat(16,N,1)];                                           % 2 words per step
F8 = [B8, pat(8,N,4), pat(8,N,5), pat(8,N,6), pat(8,N,7)];         % CAN frame, 8 bytes
S16 = typecast(pat(16,N,5), 'int16'); S32 = typecast(pat(32,N,6), 'int32');
C16 = pat(16,N,8); C16(rand(N,1) > 0.15) = 0;                      % sparse clear requests
C8 = pat(8,N,9); C8(rand(N,1) > 0.15) = 0; C32 = pat(32,N,10); C32(rand(N,1) > 0.15) = 0;
[CNT, RX] = alive_stream(N, 14);                                    % received alive counter (Max 14)
F12 = cell2mat(arrayfun(@(k) pat(8,N,20+k), 0:11, 'UniformOutput', false));   % CAN FD frames
F64 = cell2mat(arrayfun(@(k) pat(8,N,40+k), 0:63, 'UniformOutput', false));
X12 = pat(16,N,11); F64(1,63:64) = [5 0]; X12(1) = 0xABC;          % hand vector, see CP_fd64_i
t = (0:N-1)'*Ts;
src = struct('bits',{{'boolean',BITS}}, 'w32',{{'IntScal_u32',W32}}, 'w16',{{'IntScal_u16',W16}}, ...
             'w8',{{'IntScal_u8',W8}}, 'b8',{{'IntScal_u8',B8}}, 'h16',{{'IntScal_u16',H16}}, ...
             'f8',{{'IntScal_u8',F8}}, 's16',{{'IntScal_s16',S16}}, 's32',{{'IntScal_s32',S32}}, ...
             'c16',{{'IntScal_u16',C16}}, 'c8',{{'IntScal_u8',C8}}, 'c32',{{'IntScal_u32',C32}}, 'cnt',{{'IntScal_u8',CNT}}, 'rx',{{'boolean',RX}}, ...
             'f12',{{'IntScal_u8',F12}}, 'f64',{{'IntScal_u8',F64}}, 'x12',{{'IntScal_u16',X12}});

T = { % instance  block                       params                                                            port sources      post
    'P32'      'lib_bits/BitPack'          {'WordLength','32','NumBits','32'}                                     {'bits(1:32)'}     ''
    'P16'      'lib_bits/BitPack'          {'WordLength','16','NumBits','16'}                                     {'bits(1:16)'}     ''
    'P8'       'lib_bits/BitPack'          {'WordLength','8','NumBits','8'}                                       {'bits(1:8)'}      ''
    'P32_n20'  'lib_bits/BitPack'          {'WordLength','32','NumBits','20'}                                     {'bits(1:20)'}     ''
    'P8_n1'    'lib_bits/BitPack'          {'WordLength','8','NumBits','1'}                                       {'bits(1)'}        ''
    'U32'      'lib_bits/BitUnpack'        {'WordLength','32','NumBits','32'}                                     {'w32'}            ''
    'U16'      'lib_bits/BitUnpack'        {'WordLength','16','NumBits','16'}                                     {'w16'}            ''
    'U8'       'lib_bits/BitUnpack'        {'WordLength','8','NumBits','8'}                                       {'w8'}             ''
    'U32_n20'  'lib_bits/BitUnpack'        {'WordLength','32','NumBits','20'}                                     {'w32'}            ''
    'U8_n1'    'lib_bits/BitUnpack'        {'WordLength','8','NumBits','1'}                                       {'w8'}             ''
    'J4x8'     'lib_bits/WordJoin'         {'Format','4 x u8 -> u32'}                                             {'b8(1:4)'}        ''
    'J2x16'    'lib_bits/WordJoin'         {'Format','2 x u16 -> u32'}                                            {'h16(1:2)'}       ''
    'J2x8'     'lib_bits/WordJoin'         {'Format','2 x u8 -> u16'}                                             {'b8(1:2)'}        ''
    'S4x8'     'lib_bits/WordSplit'        {'Format','u32 -> 4 x u8'}                                             {'w32'}            ''
    'S2x16'    'lib_bits/WordSplit'        {'Format','u32 -> 2 x u16'}                                            {'w32'}            ''
    'S2x8'     'lib_bits/WordSplit'        {'Format','u16 -> 2 x u8'}                                             {'w16'}            ''
    'BW32_k0'  'lib_bits/BitWrite'         {'BitIndex','0'}                                                       {'w32','bits(1)'}  ''
    'BW8_k7'   'lib_bits/BitWrite'         {'BitIndex','7'}                                                       {'w8','bits(2)'}   ''
    'BS32'     'lib_bits/ByteSwap'         {'WordLength','32'}                                                    {'w32'}            ''
    'BS16'     'lib_bits/ByteSwap'         {'WordLength','16'}                                                    {'w16'}            ''
    'ST16'     'lib_bits/StickyFlags'      {'WordLength','16','IC','0'}                                                      {'w16','c16'}      ''
    'ST8'      'lib_bits/StickyFlags'      {'WordLength','8','IC','0'}                                                       {'w8','c8'}        ''
    'ST32'     'lib_bits/StickyFlags'      {'WordLength','32','IC','5'}                                                      {'w32','c32'}      ''
    'FE_u'     'lib_bits/BitFieldExtract'  {'WordLength','32','StartBit','5','Length','11'}                       {'w32'}            ''
    'FE_s'     'lib_bits/BitFieldExtract'  {'WordLength','16','StartBit','3','Length','9','Signed','on'}          {'w16'}            ''
    'FE_s32'   'lib_bits/BitFieldExtract'  {'WordLength','32','StartBit','0','Length','32','Signed','on'}         {'w32'}            ''
    'FE_sc'    'lib_bits/BitFieldExtract'  {'WordLength','32','StartBit','8','Length','16','OutputType','NumScal0p01_u16'} {'w32'} 'IntScal_u16'
    'FI_u'     'lib_bits/BitFieldInsert'   {'WordLength','32','StartBit','5','Length','11'}                       {'w32','w16'}      ''
    'FI_s'     'lib_bits/BitFieldInsert'   {'WordLength','16','StartBit','3','Length','9','Signed','on'}          {'w16','s16'}      ''
    'FI_s32'   'lib_bits/BitFieldInsert'   {'WordLength','32','StartBit','0','Length','32','Signed','on'}         {'w32','s32'}      ''
    'CU_i'     'lib_can/CanSignalUnpack'   {'StartBit','12','Length','12'}                                        {'f8'}             ''
    'CU_is'    'lib_can/CanSignalUnpack'   {'StartBit','20','Length','16','Signed','on'}                          {'f8'}             ''
    'CU_m'     'lib_can/CanSignalUnpack'   {'StartBit','7','Length','16','ByteOrder','Motorola'}                  {'f8'}             ''
    'CU_ms'    'lib_can/CanSignalUnpack'   {'StartBit','21','Length','13','ByteOrder','Motorola','Signed','on'}   {'f8'}             ''
    'CU_m32'   'lib_can/CanSignalUnpack'   {'StartBit','39','Length','32','ByteOrder','Motorola','Signed','on'}   {'f8'}             ''
    'CP_i'     'lib_can/CanSignalPack'     {'StartBit','12','Length','12'}                                        {'f8','w16'}       ''
    'CP_ms'    'lib_can/CanSignalPack'     {'StartBit','21','Length','13','ByteOrder','Motorola','Signed','on'}   {'f8','s16'}       ''
    'CP_m32'   'lib_can/CanSignalPack'     {'StartBit','39','Length','32','ByteOrder','Motorola','Signed','on'}   {'f8','s32'}       ''
    % CAN FD: 12 / 64-byte frames, fields ending at the last legal bit (Intel: top bit; Motorola: LSB of the last byte)
    'CU_fd12_i' 'lib_can/CanSignalUnpack'  {'FrameBytes','12','StartBit','84','Length','12'}                    {'f12'}            ''
    'CU_fd12_m' 'lib_can/CanSignalUnpack'  {'FrameBytes','12','StartBit','79','Length','24','ByteOrder','Motorola','Signed','on'} {'f12'} ''
    'CP_fd12_i' 'lib_can/CanSignalPack'    {'FrameBytes','12','StartBit','84','Length','12'}                    {'f12','x12'}      ''
    'CP_fd12_m' 'lib_can/CanSignalPack'    {'FrameBytes','12','StartBit','79','Length','24','ByteOrder','Motorola','Signed','on'} {'f12','s32'} ''
    'CU_fd64_i' 'lib_can/CanSignalUnpack'  {'FrameBytes','64','StartBit','500','Length','12'}                   {'f64'}            ''
    'CU_fd64_m' 'lib_can/CanSignalUnpack'  {'FrameBytes','64','StartBit','495','Length','24','ByteOrder','Motorola'} {'f64'}     ''
    'CP_fd64_i' 'lib_can/CanSignalPack'    {'FrameBytes','64','StartBit','500','Length','12'}                   {'f64','x12'}      ''
    'CP_fd64_m' 'lib_can/CanSignalPack'    {'FrameBytes','64','StartBit','495','Length','24','ByteOrder','Motorola'} {'f64','w32'} ''
    'C8'       'lib_can/Crc8'              {}                                                                     {'f8'}             ''
    'C8_h2f'   'lib_can/Crc8'              {'Polynomial','8H2F (0x2F)'}                                           {'b8'}             ''
    'C8_0'     'lib_can/Crc8'              {'StartValue','0','XorOut','0'}                                            {'f8'}             ''
    'C16'      'lib_can/Crc16'             {}                                                                     {'f8'}             ''
    'C16_x'    'lib_can/Crc16'             {'StartValue','0','XorOut','0xFFFF'}                                       {'b8'}             ''
    'AC14'     'lib_can/AliveCounter'      {}                                                                     {}                 ''
    'AC255'    'lib_can/AliveCounter'      {'CounterMax','255'}                                                     {}                 ''
    'AC_ts'    'lib_can/AliveCounter'      {'CounterMax','14','Ts','0.02'}                                          {}                 ''
    'AK3'      'lib_can/AliveCheck'        {'CounterMax','14','MaxDelta','3'}                                    {'cnt','rx'}       ''
    'AK1'      'lib_can/AliveCheck'        {'CounterMax','14','MaxDelta','1'}                                    {'cnt','rx'}       ''
    'RL32_5'   'lib_bits/Rotate'           {'WordLength','32','Direction','left','Bits','5'}                      {'w32'}            ''
    'RR16_3'   'lib_bits/Rotate'           {'WordLength','16','Direction','right','Bits','3'}                     {'w16'}            ''
    'RL8_0'    'lib_bits/Rotate'           {'WordLength','8','Bits','0'}                                          {'w8'}             ''
    'RR32_31'  'lib_bits/Rotate'           {'WordLength','32','Direction','right','Bits','31'}                    {'w32'}            ''
    'PC32'     'lib_bits/PopCount'         {'WordLength','32'}                                                    {'w32'}            ''
    'PC16'     'lib_bits/PopCount'         {'WordLength','16'}                                                    {'w16'}            ''
    'PC8'      'lib_bits/PopCount'         {'WordLength','8'}                                                     {'w8'}             ''
    'PA32'     'lib_bits/Parity'           {'WordLength','32'}                                                    {'w32'}            ''
    'PA16'     'lib_bits/Parity'           {'WordLength','16'}                                                    {'w16'}            ''
    'PA8'      'lib_bits/Parity'           {'WordLength','8'}                                                     {'w8'}             ''
    'FF32'     'lib_bits/FindFirstSet'     {'WordLength','32'}                                                    {'w32'}            ''
    'FF16'     'lib_bits/FindFirstSet'     {'WordLength','16'}                                                    {'w16'}            ''
    'FF8'      'lib_bits/FindFirstSet'     {'WordLength','8'}                                                     {'w8'}             ''};

% ---- model ----
if bdIsLoaded(mdl), close_system(mdl,0); end
f = fullfile(td,[mdl '.slx']); if isfile(f), delete(f); end
new_system(mdl); set_param(mdl,'DataDictionary','toolkit_test.sldd');
load_system('toolkit_test'); load_system('lib_bits'); load_system('lib_can');
cs = copy(getActiveConfigSet('toolkit_test')); cs.Name = 'ToolkitERT';
attachConfigSet(mdl, cs, true); setActiveConfigSet(mdl, cs.Name);
set_param(cs,'IntegerOverflowMsg','error','IntegerSaturationMsg','error');   % library blocks must not overflow/saturate (toolkit_test allows both: corner-case tests)
set_param(mdl,'StopTime',num2str((N-1)*Ts));
inNames = fieldnames(src)';                                 % port order = Dataset order
for k = 1:numel(inNames)
    s = src.(inNames{k}); y = 60*k;
    add_block('simulink/Sources/In1',[mdl '/' inNames{k}],'OutDataTypeStr',s{1},'PortDimensions',num2str(size(s{2},2)), ...
        'SampleTime',num2str(Ts),'Position',[40 y 70 y+14]);
end
Z = containers.Map(); y0 = 40;
for i = 1:size(T,1)
    [nm, blk, prm, spec, post] = T{i,:};
    b = [mdl '/' nm]; add_block(blk, b, prm{:}, 'Position',[400 y0 480 y0+60]);
    try, set_param(mdl,'SimulationCommand','update'); catch, end   % mask init: ports exist
    ph = get_param(b,'PortHandles'); nIn = numel(ph.Inport); nOut = numel(ph.Outport);
    P = ports(spec); assert(size(P,1) == nIn, '%s: %d inputs vs %d sources', nm, nIn, size(P,1));
    X = cell(1, nIn);
    for k = 1:nIn
        d = src.(P{k,1}){2};
        if P{k,2} == 0, s = [P{k,1} '/1']; X{k} = d;
        else, s = sprintf('%s/%d', dmx(mdl, P{k,1}, size(d,2)), P{k,2}); X{k} = d(:,P{k,2}); end
        add_line(mdl, s, sprintf('%s/%d', nm, k), 'autorouting','on');
    end
    [Z(['y_' nm]), nOut2] = oracle(extractAfter(blk,'/'), struct(prm{:}), X, N);
    if strcmp(nm,'CP_fd64_i')   % hand vector: 0xABC at Intel 500|12 into a frame ending 05 00 -> C5 AB, rest unchanged
        z1 = Z(['y_' nm]); assert(isequal(z1(1,63:64), uint8([0xC5 0xAB])) && isequal(z1(1,1:62), F64(1,1:62)), 'CP_fd64_i hand vector');
    end
    assert(nOut == nOut2, '%s: %d outputs vs oracle %d', nm, nOut, nOut2);
    out_vec(mdl, nm, nOut, ['y_' nm], y0, post);
    y0 = y0 + 90;
end
% round trip: bits -> BitPack 32 -> BitUnpack 32 must give the bits back
add_block('lib_bits/BitPack',[mdl '/RT_pack'],'Position',[400 y0 480 y0+60]);
add_block('lib_bits/BitUnpack',[mdl '/RT_unpack'],'Position',[560 y0 640 y0+60]);
try, set_param(mdl,'SimulationCommand','update'); catch, end
for k = 1:32, add_line(mdl, sprintf('bits_dmx/%d',k), sprintf('RT_pack/%d',k), 'autorouting','on'); end
set_param(add_line(mdl,'RT_pack/1','RT_unpack/1','autorouting','on'),'Name','RT_word');
out_vec(mdl, 'RT_unpack', 32, 'y_RT', y0, ''); Z('y_RT') = BITS;
save_system(mdl, f); addFile(proj, f);

ds = Simulink.SimulationData.Dataset;
for k = 1:numel(inNames), ds = ds.addElement(timeseries(src.(inNames{k}){2}, t, 'Name',inNames{k}), inNames{k}); end
inFile = fullfile(td,'bits_test_input.mat'); save(inFile,'ds'); addFile(proj, inFile);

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
    assert(numel(v.Data) == numel(z), '%s: %d values vs oracle %d', el.Name, numel(v.Data), numel(z));
    if ndims(v.Data) == 3, z = permute(z, [2 3 1]); end      % vector outputs log as n x 1 x N
    if isenum(v.Data), z = feval(class(v.Data), z); else, z = cast(z, class(v.Data)); end
    v.Data = reshape(z, size(v.Data)); el.Values = v;
    bl = bl.setElement(k, el);
end
blFile = fullfile(td,'bits_test_baseline.mat'); save(blFile,'bl'); addFile(proj, blFile);

% ---- "Bits" suite in toolkit_test.mldatx (recreated) ----
tf = sltest.testmanager.load(fullfile(td,'toolkit_test.mldatx'));
ts = getTestSuites(tf); old = ts(strcmp({ts.Name},'Bits')); if ~isempty(old), remove(old); end
ts = createTestSuite(tf,'Bits');
for mode = ["MIL","SIL"]
    tc = createTestCase(ts,'baseline',"Bits_" + mode);
    setProperty(tc,'Model',mdl,'HarnessOwner',mdl,'HarnessName',[mdl '_' char(mode)]);
    tin = addInput(tc, inFile); map(tin, 0);                    % 0 = map by block name
    bc = addBaselineCriteria(tc, blFile); bc.AbsTol = 0;
end
add_pil_case(ts, mdl, 'Bits_PIL', inFile, blFile);       % RP2040 board, tag PIL
dflt = getTestCases(ts); dflt = dflt(~startsWith({dflt.Name},'Bits_')); for k = 1:numel(dflt), remove(dflt(k)); end
saveToFile(tf);
fprintf('%s: %d outputs, N=%d\n', mdl, Z.Count, N);

% ======================================================================
function w = pat(wl, N, seed)
% 0, max, walking 1, walking 0, alternating, then random (seed shifts the rows)
mx = 2^wl - 1; p = 2.^(0:wl-1)';
a = sum(2.^(0:2:wl-1));
w = [0; mx; p; mx - p; a; mx - a];
w = [w; randi([0 mx], N - numel(w), 1)];
if nargin > 2, w = circshift(w, 7*seed); end
w = cast(w, sprintf('uint%d', wl));
end

function [cnt, rx] = alive_stream(N, mx)
% received counter: mostly +1 (wraps after mx), with gaps (rx false), repeats, small and large
% jumps and out-of-range values; the first message arrives at step 1
c = 0; cnt = zeros(N,1,'uint8'); rx = true(N,1);
for i = 1:N
    r = rand;
    if i == 1, r = 1; end
    if r < 0.12, rx(i) = false;
    elseif r < 0.22                                          % repeated
    elseif r < 0.34, c = mod(c + randi([2 4]), mx + 1);
    elseif r < 0.38, cnt(i) = mx + 1 + randi([0 3]); continue
    elseif r < 0.43, c = randi([0 mx]);
    else, c = mod(c + 1, mx + 1);
    end
    cnt(i) = c;
end
end

function P = ports(spec)
% 'name' = the whole root input; 'name(i:j)' = elements i..j, one per port
P = cell(0, 2);
for i = 1:numel(spec)
    nm = regexp(spec{i}, '^\w+', 'match', 'once'); el = regexp(spec{i}, '\((.*)\)', 'tokens', 'once');
    if isempty(el), P(end+1,:) = {nm, 0}; %#ok<AGROW>
    else, for e = str2num(el{1}), P(end+1,:) = {nm, e}; end, end %#ok<ST2NM,AGROW>
end
end

function d = dmx(mdl, in, n)
% one Demux per vector input, created when an element is first used (no unused ports)
d = [in '_dmx'];
if getSimulinkBlockHandle([mdl '/' d]) > 0, return; end
p = get_param([mdl '/' in], 'Position');
add_block('simulink/Signal Routing/Demux', [mdl '/' d], 'Outputs', num2str(n), 'Position', [120 p(2)-10 125 p(4)+10]);
add_line(mdl, [in '/1'], [d '/1']);
end

function [z, nOut] = oracle(blk, p, X, N)
nOut = 1;
switch blk
    case {'Crc8','Crc16'}                                    % bitwise CRC, MSB first (no table)
        if strcmp(blk,'Crc8'), w = 8; poly = 0x1D; init = 255; xo = 255; else, w = 16; poly = 0x1021; init = 65535; xo = 0; end
        if isfield(p,'Polynomial') && contains(p.Polynomial,'0x2F'), poly = 0x2F; end
        if isfield(p,'StartValue'), init = double(eval(p.StartValue)); end
        if isfield(p,'XorOut'), xo = double(eval(p.XorOut)); end
        x = double(X{1}); c = repmat(init, size(x,1), 1);
        for j = 1:size(x,2)
            c = bitxor(c, x(:,j) * 2^(w-8));
            for b = 1:8
                hi = c >= 2^(w-1); c = mod(c*2, 2^w); c(hi) = bitxor(c(hi), double(poly));
            end
        end
        z = cast(bitxor(c, xo), sprintf('uint%d', w));
    case 'AliveCounter'
        mx = 14; if isfield(p,'CounterMax'), mx = str2double(p.CounterMax); end
        n = N; if isfield(p,'Ts') && str2double(p.Ts) > 0, n = floor((N-1)*0.01/str2double(p.Ts) + 1e-9) + 1; end
        z = uint8(mod((0:n-1)', mx + 1));                      % own sample time Ts: one count per Ts
    case 'AliveCheck'                                        % sequential definition, AliveStatus values
        mx = str2double(p.CounterMax); md = str2double(p.MaxDelta); cnt = double(X{1}); rx = X{2};
        z = zeros(N, 1); prev = 0; ok = false;               % 0 FIRST_MESSAGE 1 OK 2 OK_SOME_LOST 3 REPEATED 4 NO_NEW_DATA 5 WRONG_SEQUENCE
        for i = 1:N
            if ~rx(i), z(i) = 4;
            elseif cnt(i) > mx, z(i) = 5;
            elseif ~ok, z(i) = 0; prev = cnt(i); ok = true;
            else
                d = mod(cnt(i) - prev, mx + 1);
                if d == 0, z(i) = 3; elseif d == 1, z(i) = 1; elseif d <= md, z(i) = 2; else, z(i) = 5; end
                prev = cnt(i);
            end
        end
    case {'BitPack','BitUnpack','WordJoin','WordSplit'}
        if any(strcmp(blk,{'BitPack','BitUnpack'})), wl = str2double(p.WordLength); n = str2double(p.NumBits); w = 1;
        elseif strcmp(blk,'WordJoin'), t = str2double(regexp(p.Format,'(\d+) x u(\d+) -> u(\d+)','tokens','once')); n = t(1); w = t(2); wl = t(3);
        else, t = str2double(regexp(p.Format,'u(\d+) -> (\d+) x u(\d+)','tokens','once')); wl = t(1); n = t(2); w = t(3); end
        x = uint64([X{:}]);
        if any(strcmp(blk,{'BitPack','WordJoin'}))           % y = OR of part_k << w*k
            z = zeros(size(x,1),1,'uint64');
            for k = 0:n-1, z = bitor(z, bitshift(x(:,k+1), w*k)); end
            z = cast(z, sprintf('uint%d', wl));
        else                                                 % part_k = (u >> w*k) AND (2^w - 1)
            z = zeros(size(x,1), n, 'uint64');
            for k = 0:n-1, z(:,k+1) = bitand(bitshift(x, -w*k), uint64(2^w - 1)); end
            if w == 1, z = logical(z); else, z = cast(z, sprintf('uint%d', w)); end
            nOut = n;
        end
    case 'BitWrite'                                          % bitset with the boolean as value
        k = str2double(p.BitIndex); z = X{1};
        z(X{2}) = bitset(z(X{2}), k+1, 1); z(~X{2}) = bitset(z(~X{2}), k+1, 0);
    case 'ByteSwap'
        z = swapbytes(X{1});
    case 'Rotate'                                            % bit k moves to bit (k + r) mod n, right = -r
        n = str2double(p.WordLength); r = str2double(p.Bits);
        if isfield(p,'Direction') && strcmp(p.Direction,'right'), r = -r; end
        x = X{1}; z = zeros(size(x), 'uint64');
        for k = 0:n-1, z = bitor(z, bitshift(uint64(bitget(x, k+1)), mod(k + r, n))); end
        z = cast(z, class(x));
    case {'PopCount','Parity','FindFirstSet'}                % bit by bit, from the top: f ends at the lowest set bit
        n = str2double(p.WordLength); x = X{1}; c = zeros(N,1); f = n*ones(N,1);
        for k = n-1:-1:0, bk = double(bitget(x, k+1)); c = c + bk; f(bk == 1) = k; end
        switch blk
            case 'PopCount', z = uint8(c);
            case 'Parity', z = mod(c, 2) == 1;
            otherwise, z = uint8(f);
        end
    case 'StickyFlags'                                       % sequential definition
        z = X{1}; F = cast(str2double(p.IC), class(z));
        for i = 1:numel(z), F = bitand(bitor(F, X{1}(i)), bitcmp(X{2}(i))); z(i) = F; end
    case {'BitFieldExtract','CanSignalUnpack'}
        [pos, len, sg] = fieldbits(p);
        B = frame_bits(X{1});                                % N x total, column f+1 = frame bit f
        r = zeros(size(B,1), 1, 'int64');
        for i = 0:len-1, r = r + int64(B(:, pos(i+1)+1)) * int64(2)^i; end
        if sg, ng = r >= int64(2)^(len-1); r(ng) = r(ng) - int64(2)^len; end
        z = r;                                               % class set from the simulation
    case {'BitFieldInsert','CanSignalPack'}
        [pos, len] = fieldbits(p);
        raw = mod(int64(X{2}), int64(2)^len);                % two's complement bits of the value
        B = frame_bits(X{1});
        for i = 0:len-1, B(:, pos(i+1)+1) = bitget(raw, i+1); end
        z = frame_words(B, X{1});
end
end

function [pos, len, sg] = fieldbits(p)
% frame / word bit position of value bit i (LSB first)
start = str2double(p.StartBit); len = str2double(p.Length);
sg = isfield(p,'Signed') && strcmp(p.Signed,'on');
if isfield(p,'ByteOrder') && strcmp(p.ByteOrder,'Motorola')
    % big-endian stream bit s: byte floor(s/8), bit 7 - mod(s,8); the DBC start bit is the MSB
    s0 = 8*floor(start/8) + 7 - mod(start,8);
    s = s0 + (len-1:-1:0);                                   % value bit i at stream bit s(i+1)
    pos = 8*floor(s/8) + 7 - mod(s,8);
else
    pos = start + (0:len-1);
end
end

function B = frame_bits(x)
% N x (elements*width) logical, column f+1 = little-endian bit f
w = 8*numel(typecast(x(1),'uint8'));
B = false(size(x,1), size(x,2)*w);
for e = 0:size(x,2)-1, for b = 0:w-1, B(:, e*w + b + 1) = bitget(x(:,e+1), b+1); end, end
end

function x = frame_words(B, x)
w = 8*numel(typecast(x(1),'uint8'));
for e = 0:size(x,2)-1
    v = zeros(size(x,1), 1, 'uint64');
    for b = 0:w-1, v = bitor(v, bitshift(uint64(B(:, e*w + b + 1)), b)); end
    x(:,e+1) = cast(v, class(x));
end
end

function out_vec(mdl, nm, n, onm, y, post)
% one root outport per block: scalar / vector port, or several outputs muxed into a vector;
% post = stored-integer conversion before the outport (e.g. scaled output -> IntScal)
add_block('simulink/Sinks/Out1',[mdl '/' onm],'Position',[760 y+20 790 y+34]);
if n == 1
    s = [nm '/1'];
    if ~isempty(post)
        c = [onm '_si']; add_block('simulink/Signal Attributes/Data Type Conversion',[mdl '/' c],'OutDataTypeStr',post, ...
            'ConvertRealWorld','Stored Integer (SI)','Position',[620 y+15 680 y+45]);
        set_param(add_line(mdl, s, [c '/1'], 'autorouting','on'), 'Name', [onm '_raw']); s = [c '/1'];
    end
    set_param(add_line(mdl, s, [onm '/1'],'autorouting','on'),'Name',onm);
else
    mx = [onm '_mux']; add_block('simulink/Signal Routing/Mux',[mdl '/' mx],'Inputs',num2str(n),'Position',[680 y 685 y+60]);
    for k = 1:n, add_line(mdl, sprintf('%s/%d',nm,k), sprintf('%s/%d',mx,k), 'autorouting','on'); end
    set_param(add_line(mdl,[mx '/1'],[onm '/1'],'autorouting','on'),'Name',onm);
end
end
