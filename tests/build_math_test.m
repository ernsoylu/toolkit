%BUILD_MATH_TEST Build math_test.slx: every lib_math block over all 2^16 inputs, the MAT
% input, MIL/SIL harnesses, the oracle baseline and the "Math" test suite in toolkit_test.mldatx.
% Re-run after changing a lib_math block (deletes and recreates everything).
% The oracle is int64 integer math written from the block definitions, not from the blocks'
% method: the CORDIC with signed values and floor division (the blocks use unsigned offset
% binary), the table interpolation and the rounding to 1e-4 by exact integer division.
% It also checks the accuracy against sin/cos/atan2/2*pi in double (errors stated in the masks).
% atan2 inputs (NumScal0p01_s16: any 16-bit scaling works): edge cases, every pair in
% -64..64, then random pairs (2^32 pairs cannot be run exhaustively). sqrt: every u16 value
% (16-bit SqrtBit); u32 edges, squares and rounding boundaries, then random values.

proj = currentProject; td = fullfile(char(proj.RootFolder),'tests');
mdl = 'math_test'; Ts = 0.01; N = 65536;
PHI = uint16(0:N-1)';                                   % every phase
XS = int16(-32768:32767)';                              % every AngScal0p0001_s16 stored integer
t = (0:N-1)'*Ts;
XF = fi(zeros(N,1), numerictype(1, 16, 1e-4, 0)); XF.int = XS;   % the inport loads fi data of its type
M20 = '20 steps, no multiply';
rng(2026); E = [0 0; 1 0; -1 0; 0 1; 0 -1; 32767 0; -32768 0; 0 32767; 0 -32768; 32767 32767; -32768 -32768; ...
    32767 -32768; -32768 32767; 1 1; -1 -1; 1 -1; -1 1; 32767 1; 1 32767; -32768 1; 1 -32768; 32767 32766];
[g1, g2] = ndgrid(-64:64); G = [E; g1(:) g2(:)];                   % rows (x, y)
G = [G; randi([-32768 32767], N - size(G,1), 2)];
nt = numerictype(1, 16, 0.01, 0);
AY = fi(zeros(N,1), nt); AY.int = int16(G(:,2)); AX = fi(zeros(N,1), nt); AX.int = int16(G(:,1));
% sqrt inputs: every u16 value (16-bit SqrtBit); u32: edges, powers of 2 and 4 (+-1), squares k^2 and the rounding
% boundaries k^2 +- 1, k^2 +- k, k^2 + k + 1, then random values
X16 = uint16(0:N-1)';
k = randi([0 65535], 3000, 1); P = 2.^(0:31)';
X32 = [0; 1; 2; 3; 4; 5; 8; 9; 15; 16; 17; 24; 25; 26; 65535; 65536; 65537; 2^30-1; 2^30; 2^31; 2^32-2; 2^32-1; ...
    4294836224; 4294836225; 4294836226; 4294901759; 4294901760; 4294901761; P; P-1; P+1; ...
    k.^2; k.^2-1; k.^2+1; k.^2+k; k.^2+k+1; k.^2-k];
X32 = X32(X32 >= 0 & X32 <= 2^32-1);
X32 = uint32([X32; randi([0 2^32-1], N - numel(X32), 1)]);
% exp2 input u (Q16 exponent, s32): edges, every 4th fraction in [-1, 1), clamp boundaries, random (half in +-20)
U = [0; 1; -1; 65535; -65535; 65536; -65536; 2^31-1; -2^31; 2^31-65536; -2^31+1; 16*65536; 16*65536-1; -17*65536; ...
    -17*65536-1; -16*65536; 15*65536+65535; 32767*65536; -32768*65536+1; (0:4:65535)'; -(1:4:65535)'];
U = int32([U; randi([-20*65536 20*65536], 16000, 1); randi([-2^31 2^31-1], N - numel(U) - 16000, 1)]);
% exp input (NumScal0p0001_s32): edges, the u32 clamp (12.97) and the |x| clamp (44000), +-30 dense, full range
XE = [0; 1; -1; 10000; -10000; 129700; 129710; 129720; -1e6; 440000000; 440000001; -440000000; -440000001; ...
    2^31-1; -2^31; 227000000; -227000000];
XE = [XE; randi([-300000 300000], 30000, 1); randi([-2^31 2^31-1], N - numel(XE) - 30000, 1)];
XEF = fi(zeros(N,1), numerictype(1, 32, 1e-4, 0)); XEF.int = int32(XE);
AS = int16(-32768:32767)';                                % asin / acos: every NumScal0p0001_s16 value
ASF = fi(zeros(N,1), numerictype(1, 16, 1e-4, 0)); ASF.int = AS;
src = {'phi', 'IntScal_u16', PHI; 'x_rad', 'AngScal0p0001_s16', XF; 'at_y', 'NumScal0p01_s16', AY; 'at_x', 'NumScal0p01_s16', AX; ...
    'sq_x', 'IntScal_u32', X32; 'sq_x16', 'IntScal_u16', X16; 'ex_u', 'IntScal_s32', U; 'ex_x', 'NumScal0p0001_s32', XEF; ...
    'as_x', 'NumScal0p0001_s16', ASF};

T = { % instance  block                     inputs              outputs        mask parameters
    'LUT'      'lib_math/SinCosLut'      {'phi'}             {'sin','cos'}  {}
    'CORDIC'   'lib_math/SinCosCordic'   {'phi'}             {'sin','cos'}  {}
    'A2P'      'lib_math/AngleToPhase'   {'x_rad'}           {'phi'}        {}
    'P2A'      'lib_math/PhaseToAngle'   {'phi'}             {'rad'}        {}
    'ATL'      'lib_math/Atan2Lut'       {'at_y','at_x'}     {'phi'}        {}
    'ATC'      'lib_math/Atan2Cordic'    {'at_y','at_x'}     {'phi'}        {}
    'SQB'      'lib_math/SqrtBit'        {'sq_x'}            {'y'}          {'InputBits','32'}
    'SQB16'    'lib_math/SqrtBit'        {'sq_x16'}          {'y'}          {'InputBits','16'}
    'SQL'      'lib_math/SqrtLut'        {'sq_x'}            {'y'}          {}
    'RSQ'      'lib_math/RsqrtLut'       {'sq_x'}            {'m','e'}      {}
    'RQU'      'lib_math/RsqrtLutU32'    {'sq_x'}            {'y'}          {}
    'LG12'     'lib_math/Log2'           {'sq_x'}            {'y'}          {}
    'LG20'     'lib_math/Log2'           {'sq_x'}            {'y'}          {'Method', M20}
    'LN'       'lib_math/Ln'             {'sq_x'}            {'ln'}         {'InputStep', '1e-4'}
    'LN20'     'lib_math/Ln'             {'sq_x'}            {'ln'}         {'Method', M20}
    'E2'       'lib_math/Exp2'           {'ex_u'}            {'m','e'}      {}
    'E2U'      'lib_math/Exp2U32'        {'ex_u'}            {'y'}          {'Method', M20}
    'EX'       'lib_math/Exp'            {'ex_x'}            {'m','e'}      {'Method', M20}
    'EXU'      'lib_math/ExpU32'         {'ex_x'}            {'exp'}        {}
    'E2_20'    'lib_math/Exp2'           {'ex_u'}            {'m','e'}      {'Method', M20}
    'E2U_12'   'lib_math/Exp2U32'        {'ex_u'}            {'y'}          {}
    'EX_12'    'lib_math/Exp'            {'ex_x'}            {'m','e'}      {}
    'EXU_20'   'lib_math/ExpU32'         {'ex_x'}            {'exp'}        {'Method', M20}
    'TAN'      'lib_math/Tan'            {'phi'}             {'tan'}        {}
    'AS'       'lib_math/Asin'           {'as_x'}            {'rad'}        {}
    'AC'       'lib_math/Acos'           {'as_x'}            {'rad'}        {}};
dec_out = containers.Map({'sin','cos','rad','tan','ln','exp'}, ...   % decimal outputs, compared as stored integers
    {'IntScal_s16','IntScal_s16','IntScal_s16','IntScal_s32','IntScal_s32','IntScal_u32'});

% ---- oracle + accuracy ----
ref = 2*pi*double(PHI)/65536;
Z = containers.Map();
[zs, zc] = quadrants(PHI, @lut_q15); Z('y_LUT_sin') = zs; Z('y_LUT_cos') = zc;
[zs, zc] = quadrants(PHI, @cordic_q15); Z('y_CORDIC_sin') = zs; Z('y_CORDIC_cos') = zc;
Z('y_A2P_phi') = a2p(XS);
for m = {'LUT', 0.77; 'CORDIC', 0.70}'
    e = max(abs([double(Z(['y_' m{1} '_sin'])) - 1e4*sin(ref); double(Z(['y_' m{1} '_cos'])) - 1e4*cos(ref)]));
    assert(e <= m{2}, '%s: max error %.3f e-4 > %.2f', m{1}, e, m{2}); fprintf('%s: max error %.3f e-4\n', m{1}, e);
end
pe = mod(double(Z('y_A2P_phi')) - double(XS)*1e-4*65536/(2*pi) + 32768, 65536) - 32768;
assert(max(abs(pe)) <= 0.53, 'AngleToPhase: %.3f LSB', max(abs(pe))); fprintf('A2P: max error %.3f phase LSB\n', max(abs(pe)));
Z('y_P2A_rad') = p2a(PHI);
ps = double(PHI) - 65536*(PHI >= 32768);                 % signed phase, [-pi, pi)
re = max(abs(double(Z('y_P2A_rad')) - ps*2*pi/65536*1e4));
assert(re <= 0.506, 'PhaseToAngle: %.4f e-4', re); fprintf('P2A: max error %.4f e-4 rad\n', re);
Z('y_ATL_phi') = atan2_phase(G(:,1), G(:,2), @atan_lut);
Z('y_ATC_phi') = atan2_phase(G(:,1), G(:,2), @atan_cordic);
aref = mod(atan2(G(:,2), G(:,1)) / (2*pi) * 65536, 65536);
for m = {'ATL', 0.84; 'ATC', 1.0}'
    z = double(Z(['y_' m{1} '_phi'])); e = mod(z - aref + 32768, 65536) - 32768;
    assert(z(1) == 0 && max(abs(e)) <= m{2}, '%s: max error %.3f LSB', m{1}, max(abs(e)));
    fprintf('%s: max error %.3f phase LSB\n', m{1}, max(abs(e)));
end
Z('y_SQB_y') = isqrt_round(X32); Z('y_SQL_y') = Z('y_SQB_y'); Z('y_SQB16_y') = isqrt_round(X16);
ok = X32 < 4294901761;                                  % above: round(sqrt(x)) = 65536 is clamped to 65535
zq = Z('y_SQB_y'); e = max(abs(double(zq) - sqrt(double(X32))) .* ok);
assert(e <= 0.5 && all(zq(~ok) == 65535), 'sqrt: %.3f', e);
[zm, ze] = rsqrt_table(X32); Z('y_RSQ_m') = zm; Z('y_RSQ_e') = ze;
nz = X32 > 0; lsb = 2.^(-15 - double(ze(nz)));
re = max(abs(double(zm(nz)) .* lsb - 1 ./ sqrt(double(X32(nz)))) ./ lsb);
p4 = X32 == 4.^round(log(double(X32))/log(4)) & nz;
assert(re <= 1.3 && all(double(zm(p4)) == 32768) && zm(1) == 65535 && ze(1) == 0, 'rsqrt: %.3f LSB', re);
fprintf('SQRT: max error %.3f LSB (exact rounding), RSQRT: max error %.3f mantissa LSB\n', e, re);
Z('y_RQU_y') = uint32(int64(zm) .* 2.^(16 - int64(ze)));
nz = X32 > 0; xd = double(X32(nz));
for m = {'LG12', 12, 94548, 0.52; 'LG20', 20, 0, 0.61}'
    Z(['y_' m{1} '_y']) = uint32(log2_q16(X32, m{2}, m{3}));
    zl = double(Z(['y_' m{1} '_y'])); el = max(abs(zl(nz) - log2(xd) * 65536));
    assert(el <= m{4} && zl(1) == 0, '%s: %.3f LSB', m{1}, el); fprintf('%s: max error %.3f Q16 LSB\n', m{1}, el);
end
for m = {'LN', 12, 94548, 1e-4, 1.1; 'LN20', 20, 0, 1, 0.6}'
    zl = ln_dec(X32, m{2}, m{3}, m{4}); Z(['y_' m{1} '_ln']) = zl;
    el = max(abs(double(zl(nz)) - log(xd * m{4}) * 1e4));
    assert(el <= m{5} && zl(1) == intmin('int32'), '%s: %.3f LSB', m{1}, el); fprintf('%s: max error %.3f LSB (1e-4)\n', m{1}, el);
end
[mq, ex] = exp2_q30(U < 0, abs(int64(U)), 12, 45426); [zm, ze] = to_mant(mq, ex, false);
Z('y_E2_m') = zm; Z('y_E2_e') = ze;
ok = ~(ze == 32767 & zm == 65535 & double(U) / 65536 > 32767);
me = max(abs(double(zm(ok)) - 2.^(15 + double(U(ok)) / 65536 - double(ze(ok)))));
assert(me <= 0.8, 'Exp2: %.3f', me); fprintf('E2: max error %.3f mantissa LSB (Q15)\n', me);
[mq, ex] = exp2_q30(U < 0, abs(int64(U)), 20, 0); zy = to_u32(mq, ex - 14); Z('y_E2U_y') = zy;
rf = 2.^(double(U) / 65536) * 65536; ok = rf < 2^32 - 1;
ee = max(abs(double(zy(ok)) - rf(ok)) - 8e-6 * rf(ok));
assert(ee <= 0.6 && all(zy(~ok) == intmax('uint32')), 'Exp2U32: %.3f', ee); fprintf('E2U: max error %.3f LSB + 8e-6 relative\n', ee);
[zm, ze] = exp_dec(XE, 20, 0, 'mant'); Z('y_EX_m') = zm; Z('y_EX_e') = ze;
ok = abs(XE) < 2e8; me = max(abs(double(zm(ok)) - 2.^(15 + XE(ok) * 1e-4 / log(2) - double(ze(ok)))));
assert(me <= 1.2, 'Exp: %.3f', me); fprintf('EX: max error %.3f mantissa LSB (Q15)\n', me);
zy = exp_dec(XE, 12, 45426, 'u32'); Z('y_EXU_exp') = zy;
rf = exp(XE * 1e-4) * 1e4; ok = rf < 2^32 - 1;
ee = max(abs(double(zy(ok)) - rf(ok)) - 1.2e-5 * rf(ok));
assert(ee <= 0.6 && all(zy(~ok) == intmax('uint32')), 'ExpU32: %.3f', ee); fprintf('EXU: max error %.3f LSB + 1.2e-5 relative\n', ee);
% the other method of each exp wrapper (12 steps + 1 multiply <-> 20 steps)
[mq, ex] = exp2_q30(U < 0, abs(int64(U)), 20, 0); [zm, ze] = to_mant(mq, ex, false); Z('y_E2_20_m') = zm; Z('y_E2_20_e') = ze;
ok = ~(ze == 32767 & zm == 65535 & double(U) / 65536 > 32767);
me = max(abs(double(zm(ok)) - 2.^(15 + double(U(ok)) / 65536 - double(ze(ok)))));
assert(me <= 0.8, 'Exp2 (20 steps): %.3f', me); fprintf('E2_20: max error %.3f mantissa LSB (Q15)\n', me);
[mq, ex] = exp2_q30(U < 0, abs(int64(U)), 12, 45426); zy = to_u32(mq, ex - 14); Z('y_E2U_12_y') = zy;
rf = 2.^(double(U) / 65536) * 65536; ok = rf < 2^32 - 1; ee = max(abs(double(zy(ok)) - rf(ok)) - 8e-6 * rf(ok));
assert(ee <= 0.6 && all(zy(~ok) == intmax('uint32')), 'Exp2U32 (12 steps): %.3f', ee); fprintf('E2U_12: max error %.3f LSB + 8e-6 relative\n', ee);
[zm, ze] = exp_dec(XE, 12, 45426, 'mant'); Z('y_EX_12_m') = zm; Z('y_EX_12_e') = ze;
ok = abs(XE) < 2e8; me = max(abs(double(zm(ok)) - 2.^(15 + XE(ok) * 1e-4 / log(2) - double(ze(ok)))));
assert(me <= 1.2, 'Exp (12 steps): %.3f', me); fprintf('EX_12: max error %.3f mantissa LSB (Q15)\n', me);
zy = exp_dec(XE, 20, 0, 'u32'); Z('y_EXU_20_exp') = zy;
rf = exp(XE * 1e-4) * 1e4; ok = rf < 2^32 - 1; ee = max(abs(double(zy(ok)) - rf(ok)) - 1.2e-5 * rf(ok));
assert(ee <= 0.6 && all(zy(~ok) == intmax('uint32')), 'ExpU32 (20 steps): %.3f', ee); fprintf('EXU_20: max error %.3f LSB + 1.2e-5 relative\n', ee);
zt = tan_dec(PHI); Z('y_TAN_tan') = zt; tr = tan(2*pi*double(PHI)/65536); ok = mod(double(PHI), 32768) ~= 16384;
et = max((abs(double(zt(ok)) - tr(ok) * 1e4) - 0.6) ./ (1e4 * (1 + tr(ok).^2)));
assert(et <= 3e-5 && zt(16385) == intmax('int32') && zt(49153) == -intmax('int32'), 'Tan: %.3g', et);
fprintf('TAN: max error 0.6 LSB + %.2e * (1 + tan^2)\n', et);
za = asin_dec(AS); Z('y_AS_rad') = za; Z('y_AC_rad') = int16(15708 - int32(za));
xc = min(max(double(AS), -1e4), 1e4) / 1e4;
ea = max(abs(double(za) - asin(xc) * 1e4)); ec = max(abs(double(Z('y_AC_rad')) - acos(xc) * 1e4));
assert(ea <= 1.4 && ec <= 1.45, 'Asin %.3f / Acos %.3f', ea, ec); fprintf('AS: max error %.3f e-4 rad, AC: %.3f e-4 rad\n', ea, ec);

% ---- model ----
if bdIsLoaded(mdl), close_system(mdl,0); end
f = fullfile(td,[mdl '.slx']); if isfile(f), delete(f); end
new_system(mdl); set_param(mdl,'DataDictionary','toolkit_test.sldd');
load_system('toolkit_test'); load_system('lib_math');
cs = copy(getActiveConfigSet('toolkit_test')); cs.Name = 'ToolkitERT';
attachConfigSet(mdl, cs, true); setActiveConfigSet(mdl, cs.Name);
set_param(cs,'IntegerOverflowMsg','error','IntegerSaturationMsg','error');   % library blocks must not overflow/saturate (toolkit_test allows both: corner-case tests)
set_param(mdl,'StopTime',num2str((N-1)*Ts));
for k = 1:size(src,1)
    add_block('simulink/Sources/In1',[mdl '/' src{k,1}],'OutDataTypeStr',src{k,2},'SampleTime',num2str(Ts),'Position',[40 60*k 70 60*k+14]);
end
y0 = 40;
for i = 1:size(T,1)
    [nm, blk, ins, outs, prm] = T{i,:};
    add_block(blk, [mdl '/' nm], 'Position', [300 y0 410 y0+80], prm{:});
    for k = 1:numel(ins), add_line(mdl, [ins{k} '/1'], sprintf('%s/%d', nm, k), 'autorouting', 'on'); end
    for k = 1:numel(outs)
        o = sprintf('y_%s_%s', nm, outs{k}); y = y0 + 40*(k-1); s = sprintf('%s/%d', nm, k);
        if isKey(dec_out, outs{k})                            % NumScal / AngScal -> stored integer (baseline in plain integers)
            c = [o '_si']; add_block('simulink/Signal Attributes/Data Type Conversion',[mdl '/' c],'OutDataTypeStr',dec_out(outs{k}), ...
                'ConvertRealWorld','Stored Integer (SI)','Position',[520 y 580 y+30]);
            set_param(add_line(mdl, s, [c '/1'], 'autorouting','on'), 'Name', [o '_raw']); s = [c '/1'];
        end
        add_block('simulink/Sinks/Out1',[mdl '/' o],'Position',[680 y+8 710 y+22]);
        set_param(add_line(mdl, s, [o '/1'], 'autorouting','on'), 'Name', o);
    end
    y0 = y0 + 120;
end
save_system(mdl, f); addFile(proj, f);

ds = Simulink.SimulationData.Dataset;
for k = 1:size(src,1), ds = ds.addElement(timeseries(src{k,3}, t, 'Name',src{k,1}), src{k,1}); end
inFile = fullfile(td,'math_test_input.mat'); save(inFile,'ds'); addFile(proj, inFile);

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
    v.Data = reshape(cast(z, class(v.Data)), size(v.Data)); el.Values = v;
    bl = bl.setElement(k, el);
end
blFile = fullfile(td,'math_test_baseline.mat'); save(blFile,'bl'); addFile(proj, blFile);

% ---- "Math" suite in toolkit_test.mldatx (recreated) ----
tf = sltest.testmanager.load(fullfile(td,'toolkit_test.mldatx'));
ts = getTestSuites(tf); old = ts(strcmp({ts.Name},'Math')); if ~isempty(old), remove(old); end
ts = createTestSuite(tf,'Math');
for mode = ["MIL","SIL"]
    tc = createTestCase(ts,'baseline',"Math_" + mode);
    setProperty(tc,'Model',mdl,'HarnessOwner',mdl,'HarnessName',[mdl '_' char(mode)]);
    tin = addInput(tc, inFile); map(tin, 0);                    % 0 = map by block name
    bc = addBaselineCriteria(tc, blFile); bc.AbsTol = 0;
end
add_pil_case(ts, mdl, 'Math_PIL', inFile, blFile);       % RP2040 board, tag PIL
dflt = getTestCases(ts); dflt = dflt(~startsWith({dflt.Name},'Math_')); for k = 1:numel(dflt), remove(dflt(k)); end
saveToFile(tf);
fprintf('%s: %d outputs, N=%d\n', mdl, Z.Count, N);

% ======================================================================
function [s, c] = quadrants(phi, core)
% q = top 2 bits, r = low 14 bits; a = |sin r|, b = |cos r| (Q15) from core(r);
% sin/cos from the quadrant, magnitude rounded to 1e-4 (half up), sign last
p = int64(phi); q = idivide(p, int64(16384), 'floor'); r = p - 16384*q;
[a, b] = core(r);
ma = zeros(size(p), 'int64'); mb = ma; ss = ma; sc = ma;
k = q == 0; ma(k) = a(k); mb(k) = b(k); ss(k) =  1; sc(k) =  1;
k = q == 1; ma(k) = b(k); mb(k) = a(k); ss(k) =  1; sc(k) = -1;
k = q == 2; ma(k) = a(k); mb(k) = b(k); ss(k) = -1; sc(k) = -1;
k = q == 3; ma(k) = b(k); mb(k) = a(k); ss(k) = -1; sc(k) =  1;
s = int16(ss .* dec(ma)); c = int16(sc .* dec(mb));
end

function y = dec(m)
% Q15 magnitude -> 1e-4 units, round half up: floor((m * 10000 + 2^14) / 2^15)
y = idivide(m*10000 + 16384, int64(32768), 'floor');
end

function [a, b] = lut_q15(r)
% table of sin at 257 points (Q15), linear interpolation in 64 steps, rounded half up
tb = round(sin(pi/2*(0:256)'/256) * 32768);
assert(all(abs(sin(pi/2*(1:255)'/256)*32768 - floor(sin(pi/2*(1:255)'/256)*32768) - 0.5) > 1e-6));   % no rounding tie
tb = int64(tb);
a = interp_seg(tb, r); b = interp_seg(tb, 16384 - r);
end

function m = interp_seg(tb, z)
i = idivide(z, int64(64), 'floor'); fr = z - 64*i; i1 = min(i + 1, 256);
m = tb(i+1) + idivide((tb(i1+1) - tb(i+1)) .* fr + 32, int64(64), 'floor');
end

function [a, b] = cordic_q15(r)
% rotation CORDIC, 18 iterations, signed values (x, y scale 2^29, angle 2^32 = one turn),
% shift = floor division; the gain is applied up front
n = 18; K = prod(1 ./ sqrt(1 + 2.^(-2*(0:n-1))));
at = int64(round(atan(2.^-(0:n-1)) / (2*pi) * 2^32));
x = repmat(int64(round(K * 2^29)), size(r)); y = zeros(size(r), 'int64'); z = r * 2^16;
for i = 0:n-1
    dx = idivide(y, int64(2)^i, 'floor'); dy = idivide(x, int64(2)^i, 'floor');
    pos = z >= 0; sg = 2*int64(pos) - 1;
    x = x - sg .* dx; y = y + sg .* dy; z = z - sg .* at(i+1);
end
a = q15(y); b = q15(x);
end

function v = q15(w)
v = min(idivide(max(w, 0) + 8192, int64(16384), 'floor'), 32768);
end

function y = p2a(phi)
% signed phase ps in [-2^15, 2^15), y = sign * round-ish(|ps| * 2*pi / 2^16 / 1e-4) with the block's integer rule
p = int64(phi); ng = p >= 32768; m = p; m(ng) = 65536 - p(ng);
r = m - idivide(m*43266 + 529996, int64(2)^20, 'floor');
r(ng) = -r(ng); y = int16(r);
end

function p = atan2_phase(x, y, core)
% fold to the first octant, a = core(num, den) (phase * 2^G), unfold, round half up, y < 0 negated
x = int64(x); y = int64(y); ax = abs(x); ay = abs(y);
num = min(ax, ay); den = max(max(ax, ay), 1);
[a, G] = core(num, den); one = int64(2)^G;
sw = ay > ax; a(sw) = 16384*one - a(sw);
xn = x < 0; a(xn) = 32768*one - a(xn);
a = idivide(a + one/2, one, 'floor');
yn = y < 0; a(yn) = mod(65536 - a(yn), 65536);
p = uint16(a);
end

function [a, G] = atan_lut(num, den)
% t = round(num * 2^16 / den), table of atan at 129 points in quarter phase steps, 512-step interpolation
G = 2;
A = round(atan((0:128)'/128) / (2*pi) * 65536 * 4);
assert(all(abs(atan((1:127)'/128)/(2*pi)*65536*4 - floor(atan((1:127)'/128)/(2*pi)*65536*4) - 0.5) > 1e-6));   % no tie
A = int64(A);
t = idivide(num * 65536 + idivide(den, int64(2), 'floor'), den, 'floor');
i = idivide(t, int64(512), 'floor'); f = t - 512*i; i1 = min(i + 1, 128);
a = A(i+1) + idivide((A(i1+1) - A(i+1)) .* f + 256, int64(512), 'floor');
end

function [a, G] = atan_cordic(num, den)
% vectoring CORDIC, 16 iterations, signed values (x, y scaled by 2^13), floor division as shift,
% angle 2^32 = one turn (= phase * 2^16)
G = 16; n = 16;
at = int64(round(atan(2.^-(0:n-1)) / (2*pi) * 2^32));
x = den * 8192; y = num * 8192; z = zeros(size(num), 'int64');
for i = 0:n-1
    dx = idivide(y, int64(2)^i, 'floor'); dy = idivide(x, int64(2)^i, 'floor');
    sg = 2*int64(y >= 0) - 1;                            % y >= 0: rotate clockwise
    x = x + sg .* dx; y = y - sg .* dy; z = z + sg .* at(i+1);
end
a = max(z, 0);
end

function y = isqrt_round(x)
% round(sqrt(x)) by integer search around the double estimate: r = floor(sqrt(x)) exactly, then
% y = r + (x > r^2 + r) (sqrt(x) >= r + 1/2 <=> x >= r^2 + r + 1/4), clamped to 65535
x = int64(x); r = int64(floor(sqrt(double(x))));
r(r.^2 > x) = r(r.^2 > x) - 1; r((r+1).^2 <= x) = r((r+1).^2 <= x) + 1;
assert(all(r.^2 <= x & (r+1).^2 > x));
y = uint16(min(r + int64(x - r.^2 > r), 65535));
end

function [m, e] = rsqrt_table(x)
% 1/sqrt(x) = m * 2^(-15 - e): x1 = max(x, 1), xn = x1 * 4^h in [2^30, 2^32), u = xn / 2^32 in [0.25, 1);
% table R of 1/sqrt(u) - 1 (Q16, 385 points, first entry clamped to 65535), interpolation rounded
% half up; m = 32768 + floor((v + 1) / 2), m = 65536 -> 32768 with e - 1; x = 0 -> m = 65535
x1 = max(int64(x), 1);
h = int64(floor((31 - floor(log2(double(x1)))) / 2)); xn = x1 .* 4.^h;
assert(all(xn >= 2^30 & xn < 2^32));
R = int64(min(round((1 ./ sqrt((128 + (0:384)') / 512) - 1) * 65536), 65535));
i = idivide(xn, int64(2^23), 'floor') - 128; f = mod(idivide(xn, int64(128), 'floor'), 65536);
v = R(i+1) - idivide((R(i+1) - R(i+2)) .* f + 32768, int64(65536), 'floor');
m = 32768 + idivide(v + 1, int64(2), 'floor'); e = 16 - h;
ov = m >= 65536; m(ov) = 32768; e(ov) = e(ov) - 1;
m(x == 0) = 65535;
m = uint16(m); e = uint8(e);
end

function y = fl(a, b)
y = idivide(int64(a), int64(b), 'floor');
end

function A = sa_tab()
A = int64(round(log2(1 + 2.^-(1:20)') * 2^24));          % log2(1 + 2^-k), Q24
end

function L = log2_q16(x, K, KQ)
% msb p, mantissa m (Q30); K steps m * (1 + 2^-k) while < 2, s += log2(1 + 2^-k); residual (2 - m) / 2 / ln2 * KQ;
% L = p * 2^16 + (2^24 + 2^7 - s) >> 8; x = 0 -> 0
A = sa_tab(); xn = max(int64(x), 1); p = 31 * ones(size(xn), 'int64');
for sb = [16 8 4 2 1]
    lo = xn < 2^(32 - sb); xn(lo) = xn(lo) * 2^sb; p(lo) = p(lo) - sb;
end
m = fl(xn, 2); S = zeros(size(xn), 'int64');
for k = 1:K
    t = m + fl(m, 2^k); u = t < 2^31; m(u) = t(u); S(u) = S(u) + A(k);
end
S = S + fl(fl(2^31 - m, 128) * KQ + 32768, 65536);
L = p * 65536 + fl(2^24 + 128 - S, 256);
end

function y = ln_dec(x, K, KQ, st)
L = log2_q16(x, K, KQ); lh = fl(L, 65536); ll = L - lh * 65536;
v = fl(lh * round(log(2)*1e4*2048) + fl(ll * round(log(2)*1e4*8), 256) + 1024, 2048);
y = int32(v + round(log(st) * 1e4)); y(x == 0) = intmin('int32');
end

function [m, ex] = exp2_q30(neg, a, K, KQ)
% 2^(+-a / 2^16) = m / 2^30 * 2^ex: a = I * 2^16 + F; negative: 2^(-I - 1) * 2^(1 - F / 2^16)
A = sa_tab(); a = int64(a); ip = fl(a, 65536); F = a - ip * 65536; ex = ip;
ex(neg) = -ip(neg); nf = neg & F > 0; F(nf) = 65536 - F(nf); ex(nf) = ex(nf) - 1;
r = F * 256; m = 2^30 * ones(size(a), 'int64');
for k = 1:K
    u = r >= A(k); r(u) = r(u) - A(k); m(u) = m(u) + fl(m(u), 2^k);
end
m = m + fl(fl(m, 2^14) .* fl(r * KQ, 65536), 1024);
end

function [mo, eo] = to_mant(m, ex, lowsat)
mm = fl(m + 16384, 32768); e32 = ex; ov = mm > 65535; mm(ov) = 32768; e32(ov) = e32(ov) + 1;
hi = e32 > 32767; mm(hi) = 65535; e32(hi) = 32767;
if lowsat, lo = e32 < -32768; mm(lo) = 32768; e32(lo) = -32768; end
mo = uint16(mm); eo = int16(e32);
end

function z = to_u32(w, sh)
% round(w * 2^sh), clamped to 0 .. 2^32 - 1
w = int64(w); sh = int64(sh); z = (2^32 - 1) * ones(size(w), 'int64');
k = sh >= 0 & sh < 32; s = sh(k); wk = w(k); ok = wk <= fl(2^32 - 1, 2.^s);
zk = (2^32 - 1) * ones(size(wk), 'int64'); zk(ok) = wk(ok) .* 2.^s(ok); z(k) = zk;
k = sh < 0; s = -sh(k); wk = w(k); zk = zeros(size(wk), 'int64'); in = s < 32;
zk(in) = fl(wk(in) + 2.^(s(in) - 1), 2.^s(in)); z(k) = zk;
z = uint32(z);
end

function varargout = exp_dec(x, K, KQ, out)
% u = |x| * log2(e) * 2^16 / 1e4 (Q16, constant split as in the block), |x| <= 4.4e8, then exp2_q30
x = int64(x); neg = x < 0; a = min(abs(x), 440000000);
Kc = 65536 * log2(exp(1)) / 1e4; K0 = floor(Kc); C1 = floor((Kc - K0) * 65536); KR = round(((Kc - K0) * 65536 - C1) * 65536);
ah = fl(a, 65536); al = a - ah * 65536;
yq = a * K0 + ah * C1 + fl(al * C1 + ah * KR + fl(al * KR, 65536) + 32768, 65536);
[mq, ex] = exp2_q30(neg, yq, K, KQ);
if strcmp(out, 'mant'), [varargout{1}, varargout{2}] = to_mant(mq, ex, true);
else
    hi = fl(mq, 65536) * 625 + fl(mod(mq, 65536) * 625 + 32768, 65536);
    varargout{1} = to_u32(hi, ex - 10);
end
end

function t = tan_dec(phi)
% |sin r|, |cos r| as SinCosLut (Q15), q odd: c / a, else a / c; (num * 1e4 + den / 2) / den, negative for odd q;
% den = 0: +max (q = 1), -max (q = 3)
p = int64(phi); q = fl(p, 16384); r = p - 16384 * q; [a, c] = lut_q15(r);
od = mod(q, 2) == 1; num = a; den = c; num(od) = c(od); den(od) = a(od);
t = fl(num * 10000 + fl(den, 2), max(den, 1)); t(od) = -t(od);
z = den == 0; t(z & q == 1) = 2147483647; t(z & q == 3) = -2147483647;
t = int32(t);
end

function y = asin_dec(x)
% xc = clamp(x, +-1e4), c3 = round(sqrt(9 * (1e8 - xc^2))), phase = atan2(3 xc, c3) (table), -> rad
xc = min(max(int64(x), -10000), 10000);
c3 = isqrt_round(uint32(9 * (1e8 - xc.^2)));
y = p2a(atan2_phase(int64(c3), 3 * xc, @atan_lut));
end

function p = a2p(x)
% phi = (u + floor((u * 45128 + 1296272) / 2^20) + 31357) mod 2^16, u = x + 32768
u = int64(x) + 32768;
p = uint16(mod(u + idivide(u*45128 + 1296272, int64(2)^20, 'floor') + 31357, 65536));
end
