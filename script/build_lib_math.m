%BUILD_LIB_MATH Build lib/lib_math.slx and its "Math" entry in lib.slx. Re-run after
% changing a block (deletes and recreates lib_math). No math library and no floating point
% in the generated code: unsigned integer arithmetic only (u32), no signed shifts.
%   SinCosLut    : sin/cos of a phase, quarter-wave table (256 segments) + linear interpolation
%   SinCosCordic : sin/cos of a phase, 18-iteration CORDIC (shift and add, no multiply)
%   AngleToPhase : AngScal0p0001_s16 angle [rad] -> IntScal_u16 phase (2^16 = one turn)
%   PhaseToAngle : IntScal_u16 phase -> AngScal0p0001_s16 angle [rad] in [-pi, pi)
%   Atan2Lut     : phase of (x, y), division + first-octant atan table (128 segments)
%   Atan2Cordic  : phase of (x, y), 16-iteration vectoring CORDIC (no multiply, no division)
%   SqrtBit      : round(sqrt(x)), x u16 or u32 (mask), digit by digit, 8 or 16 steps, no multiply
%   SqrtLut      : round(sqrt(x)), x u32, normalisation + 192-segment table + exact-rounding correction
%   RsqrtLut     : 1/sqrt(x) = m * 2^(-15 - e), x u32, normalisation + 384-segment table
%   RsqrtLutU32  : 1/sqrt(x) as one u32 (Q31: y / 2^31 = 1/sqrt(x)), same core
%   Log2         : log2(x), x u32 -> Q16 (u32), shift-add (mask: 12 steps + 1 multiply / 20 steps)
%   Ln           : ln(x * step) -> NumScal0p0001_s32, from Log2 and a constant multiplication
%   Exp2         : 2^u, u Q16 (s32) -> mantissa m (Q15) and exponent e: 2^u = m * 2^(e - 15)
%   Exp2U32      : 2^u as one u32 (Q16), clamped
%   Exp          : e^x, x NumScal0p0001_s32 -> m, e (e^x = m * 2^(e - 15))
%   ExpU32       : e^x -> NumScal0p0001_u32, clamped
%   Tan          : tan of a phase (quarter-wave sin/cos table + one division) -> NumScal0p0001_s32
%   Asin / Acos  : NumScal0p0001_s16 -> AngScal0p0001_s16, via SqrtLut + Atan2Lut + PhaseToAngle links
% Phase phi: IntScal_u16, 2^16 = one turn (2*pi), so the quadrant is the top 2 bits and
% the angle wraps for free. Core results are unsigned Q15 magnitudes (0 .. 32768 = 0 .. 1);
% the magnitude is converted to NumScal0p0001_s16 (exact rounding) and the sign applied
% last, so sin(-x) = -sin(x) exactly.

proj = currentProject; ld = fullfile(char(proj.RootFolder),'lib'); L = 'lib_math';
if bdIsLoaded(L), close_system(L,0); end
f = fullfile(ld,[L '.slx']); if isfile(f), delete(f); end
new_system(L,'Library'); set_param(L,'EnableLBRepository','on');
pl = @(t) sprintf('disp(''%s'');\nport_label(''input'',1,''phi'');\nport_label(''output'',1,''y_sin'');\nport_label(''output'',2,''y_cos'');', t);
consts = 'QUARTER_TURN = 16384; QUADRANT_MASK = 16383;   % 2^14 = quarter turn';

add_masked_block([L '/SinCosLut'], [40 40 150 120], ['sin and cos of the phase phi (IntScal_u16, 2^16 = ' ...
    'one turn). Quadrant q = phi >> 14, r = phi AND 0x3FFF; |sin r| and |cos r| = |sin(quarter - r)| from a ' ...
    'quarter-wave table T (257 points, Q15, 516 bytes) with linear interpolation: i = z >> 6, f = z AND 63, ' ...
    'm = T[i] + round((T[i+1] - T[i]) * f / 64). Sign from the quadrant. Error <= 1.0 LSB Q15, ' ...
    '<= 0.77e-4 at the NumScal0p0001_s16 outputs. 2 multiplications, no loop.'], cell(0,5), ...
    sprintf(['%s\nSEG_BITS = 6; SEG_MASK = 63;   %% 256 segments of 64 phase steps\n' ...
    'T = round(sin(pi/2*(0:256)/256)*32768); T = [T, T(end)];   %% Q15; T(258) = T(257): i+1 stays in the table'], consts), ...
    pl('sin/cos\nLUT'), 'off');
sincos([L '/SinCosLut'], 'lut');

add_masked_block([L '/SinCosCordic'], [210 40 320 120], ['sin and cos of the phase phi (IntScal_u16, 2^16 = ' ...
    'one turn). Quadrant q = phi >> 14, r = phi AND 0x3FFF; sin r and cos r from one 18-iteration rotation CORDIC ' ...
    '(x, y, angle in offset binary u32: the arithmetic shift is (X >> i) - (B >> i), only unsigned shifts). ' ...
    'Sign from the quadrant. Error <= 0.73 LSB Q15, <= 0.70e-4 at the NumScal0p0001_s16 outputs. ' ...
    'No multiplication, 18 iterations (constant bound), 72-byte angle table.'], cell(0,5), consts, ...
    pl('sin/cos\nCORDIC'), 'off');
sincos([L '/SinCosCordic'], 'cordic');

add_masked_block([L '/AngleToPhase'], [380 40 490 120], ['Converts an angle x [rad] (AngScal0p0001_s16) ' ...
    'to the phase phi (IntScal_u16, 2^16 = one turn): phi = round(x * 2^16 / (2*pi)) mod 2^16, computed as ' ...
    'u = x + 32768 (stored integers), phi = (u + ((u * 45128 + 1296272) >> 20) + 31357) AND 0xFFFF ' ...
    '(the factor 1.0430378 split into 1 + 45128 / 2^20 for precision). Error <= 0.53 phase LSB ' ...
    '(9.6e-5 rad). Unsigned u32, no overflow (largest intermediate 2.96e9).'], cell(0,5), ...
    'OFFSET_SI = 32768; K_FRAC = 45128; K_ROUND = 1296272; K_SHIFT = 20; PHASE_OFFSET = 31357; PHASE_MASK = 65535;', ...
    sprintf('disp(''rad -> phase'');\nport_label(''input'',1,''x_rad'');\nport_label(''output'',1,''phi'');'), 'off');
angle_to_phase([L '/AngleToPhase']);

add_masked_block([L '/PhaseToAngle'], [550 40 660 120], ['Converts the phase phi (IntScal_u16, 2^16 = one ' ...
    'turn) to an angle [rad] in [-pi, pi) (AngScal0p0001_s16): phi >= 2^15 is negative. Magnitude m = phi or ' ...
    '2^16 - phi (0 .. 32768), y = m - ((m * 43266 + 529996) >> 20) (= round(m * 2*pi / 2^16 / 1e-4) within ' ...
    '0.505e-4 rad; the factor 0.9587380 split as 1 - 43266 / 2^20), sign applied last. Unsigned u32, largest ' ...
    'intermediate 1.42e9.'], cell(0,5), ...
    'HALF_TURN = 32768; FULL_TURN = 65536; SIGN_SHIFT = 15; K_FRAC = 43266; K_ROUND = 529996; K_SHIFT = 20;', ...
    sprintf('disp(''phase -> rad'');\nport_label(''input'',1,''phi'');\nport_label(''output'',1,''y_rad'');'), 'off');
phase_to_angle([L '/PhaseToAngle']);

at = @(t) sprintf('disp(''%s'');\nport_label(''input'',1,''y'');\nport_label(''input'',2,''x'');\nport_label(''output'',1,''phi'');', t);
atc = 'QUARTER_TURN = 16384; HALF_TURN = 32768; FULL_TURN = 65536; PHASE_MASK = 65535;';
atd = ['Phase of the vector (x, y) = atan2(y, x) as IntScal_u16 (2^16 = one turn, negative angles wrap to ' ...
    '32768 .. 65535; atan2(0, 0) = 0). x, y: the same 16-bit signed type, any scaling (stored integers are used). ' ...
    'Folded to the first octant: num = min(|x|, |y|), den = max(|x|, |y|); a = atan(num / den), then a -> 2^14 - a ' ...
    'when |y| > |x|, -> 2^15 - a when x < 0, rounded, -> 2^16 - a when y < 0 (exact symmetry). '];
add_masked_block([L '/Atan2Lut'], [40 200 150 280], [atd 'Core: t = round(num * 2^16 / den) (one u32 division, ' ...
    'den >= 1), a = A[i] + round((A[i+1] - A[i]) * f / 512), i = t >> 9, f = t AND 511, table A of atan in ' ...
    'quarter phase steps (129 points, 260 bytes). Error <= 0.84 phase LSB (8.0e-5 rad). 1 division, 1 multiplication.'], ...
    cell(0,5), sprintf(['%s\nSEG_BITS = 9; SEG_MASK = 511; T_SHIFT = 16;   %% t Q16, 128 segments of 512\n' ...
    'A = round(atan((0:128)/128)/(2*pi)*65536*4); A = [A, A(end)];   %% phase * 4; A(130) = A(129): i+1 stays in the table'], atc), ...
    at('atan2\nLUT'), 'off');
atan2_block([L '/Atan2Lut'], 'lut');
add_masked_block([L '/Atan2Cordic'], [210 200 320 280], [atd 'Core: vectoring CORDIC, 16 iterations, ' ...
    'x = den << 13, y = num << 13 rotated to y = 0 (y and angle in offset binary u32, only unsigned shifts). ' ...
    'Error <= 1.0 phase LSB (9.6e-5 rad). No multiplication, no division, 64-byte angle table.'], ...
    cell(0,5), atc, at('atan2\nCORDIC'), 'off');
atan2_block([L '/Atan2Cordic'], 'cordic');

sq = @(t, o) sprintf('disp(''%s'');\nport_label(''input'',1,''x'');\n%s', t, o);
sqd = ['x: unsigned integer (stored integer of any unsigned type is used, so a decimal type works: input step ' ...
    's^2 -> output step s, e.g. NumScal0p0001_u32 -> NumScal0p01_u16). '];
add_masked_block([L '/SqrtBit'], [380 200 490 280], ['Rounded square root y = round(sqrt(x)) (IntScal_u16). ' sqd ...
    'Input word length 16 or 32 bits (mask): 8 or 16 steps of the digit-by-digit (restoring) method, root and ' ...
    'remainder updated by unsigned add, compare, subtract and shift; rounded up when the remainder > root ' ...
    '(x > root^2 + root), clamped to 65535 (x >= 4294901761). Exact. No multiplication, no table, 8/16 iterations ' ...
    '(constant bound).'], {'InputBits', 'popup', 'Input word length (bits)', '32', {'32','16'}}, ...
    sprintf(['WL = str2double(InputBits);   %% stored-integer input type fixdt(0, WL, 0) = uint16 / uint32\n' ...
    'NSTEPS = uint32(WL / 2); BIT0 = uint32(2^(WL - 2));   %% 8 / 16 steps, first bit 4^7 / 4^15']), ...
    sq('sqrt\nbit by bit', 'port_label(''output'',1,''y'');'), 'off');
sqrt_bit([L '/SqrtBit']);
add_masked_block([L '/SqrtLut'], [550 200 660 280], ['Rounded square root y = round(sqrt(x)) (IntScal_u16). ' sqd ...
    'Input up to 32 bits. x is normalised by an even shift 2h (h = 0 .. 15, 4 stages) to xn in [2^30, 2^32); ' ...
    'v = sqrt(xn / 2^32) from a table of 193 points (Q16, 386 bytes) with linear interpolation (i = (xn >> 24) - 64, ' ...
    'f = (xn >> 8) AND 0xFFFF); y0 = round(v / 2^h); one correction step y = y0 + (x > y0^2 + y0) - (x <= y0^2 - y0) ' ...
    'makes it exact; clamped to 65535. 3 multiplications, no loop.'], cell(0,5), ...
    sprintf(['SEG_SHIFT = 24; SEG_BASE = 64; FRAC_SHIFT = 8;   %% 192 segments of 2^24 over [2^30, 2^32)\n' ...
    'H16 = 8; H8 = 4; H4 = 2; H2 = 1; Y_MAX = 65535;\n' ...
    'T = round(sqrt((64 + (0:192)) / 256) * 65536); T(end) = 65535;   %% Q16 of sqrt(xn / 2^32)']), ...
    sq('sqrt\nLUT', 'port_label(''output'',1,''y'');'), 'off');
sqrt_lut([L '/SqrtLut']);
add_masked_block([L '/RsqrtLut'], [720 200 830 280], ['Reciprocal square root 1/sqrt(x) = m * 2^(-15 - e): ' ...
    'mantissa m (IntScal_u16, 32768 .. 65535 = 1 .. 2) and exponent e (IntScal_u8, 0 .. 16). x: unsigned integer up ' ...
    'to 32 bits (stored integer; for a type with step s, 1/sqrt(real x) = m * 2^(-15 - e) / sqrt(s)). x is ' ...
    'normalised by an even shift 2h to xn in [2^30, 2^32); r - 1 = 1/sqrt(xn / 2^32) - 1 from a table of 385 points ' ...
    '(Q16, 770 bytes) with linear interpolation (i = (xn >> 23) - 128, f = (xn >> 7) AND 0xFFFF); m = 32768 + ' ...
    'round((r - 1) * 2^15), e = 16 - h (m = 65536 -> 32768, e - 1: powers of 4 are exact). Error <= 1.3 mantissa ' ...
    'LSB (3.0e-5 relative). x = 0 saturates: m = 65535, e = 0 (about 2.0, above every other result). 1 multiplication, no loop.'], ...
    cell(0,5), sprintf(['SEG_SHIFT = 23; SEG_BASE = 128; FRAC_SHIFT = 7;   %% 384 segments of 2^23 over [2^30, 2^32)\n' ...
    'H16 = 8; H8 = 4; H4 = 2; H2 = 1; E_BASE = 16; M_HALF = 32768; M_MAX = 65535;\n' ...
    'R = min(round((1 ./ sqrt((128 + (0:384)) / 512) - 1) * 65536), 65535);   %% Q16 of 1/sqrt(xn / 2^32) - 1']), ...
    sq('1/sqrt\nLUT', sprintf('port_label(''output'',1,''m'');\nport_label(''output'',2,''e'');')), 'off');
rsqrt_lut([L '/RsqrtLut']);

add_masked_block([L '/RsqrtLutU32'], [890 200 1000 280], ['Reciprocal square root as one u32: ' ...
    'y = round(2^31 / sqrt(x)) (IntScal_u32, Q31: y / 2^31 = 1/sqrt(x), 32768 .. 2^31). Same core as RsqrtLut ' ...
    '(normalisation, 384-segment table), then y = m << (16 - e). Error <= 1.3 LSB of the 16-bit mantissa (3.0e-5 ' ...
    'relative). x = 0 saturates to 65535 << 16 (about 2.0). 1 multiplication, no loop.'], ...
    cell(0,5), sprintf(['SEG_SHIFT = 23; SEG_BASE = 128; FRAC_SHIFT = 7;   %% 384 segments of 2^23 over [2^30, 2^32)\n' ...
    'H16 = 8; H8 = 4; H4 = 2; H2 = 1; E_BASE = 16; M_HALF = 32768; M_MAX = 65535;\n' ...
    'R = min(round((1 ./ sqrt((128 + (0:384)) / 512) - 1) * 65536), 65535);   %% Q16 of 1/sqrt(xn / 2^32) - 1']), ...
    sq('1/sqrt\nLUT u32', 'port_label(''output'',1,''y'');'), 'off');
rsqrt_lut([L '/RsqrtLutU32'], true);

meth = {'Method', 'popup', 'Method', '12 steps + 1 multiply', {'12 steps + 1 multiply', '20 steps, no multiply'}};
mi = @(kq) sprintf(['if strcmp(Method, ''20 steps, no multiply'')   %% shift-add steps, residual factor (0: no multiplication)\n' ...
    '    NSTEPS = uint32(20); KQ = uint32(0);\nelse\n    NSTEPS = uint32(12); KQ = uint32(%d);\nend'], kq);
pl1 = @(t, i, o) sprintf('disp(''%s'');\nport_label(''input'',1,''%s'');\nport_label(''output'',1,''%s'');', t, i, o);
pl2 = @(t, i) sprintf('disp(''%s'');\nport_label(''input'',1,''%s'');\nport_label(''output'',1,''m'');\nport_label(''output'',2,''e'');', t, i);
sad = ['Method (mask): 12 shift-add steps + 1 residual multiplication (error <= 0.52 LSB) or 20 steps without ' ...
    'multiplication (<= 0.61 LSB), 80-byte table, constant loop bound. '];
add_masked_block([L '/Log2'], [40 360 150 440], ['Binary logarithm y = round(log2(x) * 2^16) (IntScal_u32, Q16: ' ...
    '0 .. 32). x: unsigned integer up to 32 bits (stored integer; for a type with step s add log2(s)). x = 0 ' ...
    'saturates to 0 (log2(1)). msb p by 5 compare/shift stages, mantissa m in [1, 2); steps t = m * (1 + 2^-k), ' ...
    'kept while t < 2, sum of log2(1 + 2^-k) (Q24 table) = 1 - log2(m); y = p * 2^16 + that. ' sad], meth, mi(94548), ...
    pl1('log2', 'x', 'y'), 'off');
mf_block([L '/Log2'], 'x', '', 'IntScal_u32', 'log2_core', log2_main(), {'y', 'uint32', 'IntScal_u32'}, ...
    'x (unsigned, up to 32 bits, any scaling)', 'y = round(log2(x) * 2^16); x = 0 -> 0. Shift-add, see the mask description.', ...
    'y (IntScal_u32, Q16)');
add_masked_block([L '/Ln'], [210 360 320 440], ['Natural logarithm y = ln(x * InputStep) (NumScal0p0001_s32). ' ...
    'x: unsigned integer up to 32 bits (stored integer), InputStep: real value of one stored step (mask, e.g. 1e-4 ' ...
    'for NumScal0p0001_u32). L = log2(x) (Q16, as Log2), y = round(L * ln2 * 1e4 / 2^16) + round(ln(InputStep) * 1e4): ' ...
    'L = Lh * 2^16 + Ll, (Lh * 14195654 + ((Ll * 55452) >> 8) + 1024) >> 11 (u32, Q11). Error <= 0.6 LSB ' ...
    'with InputStep = 1, <= 1.0 LSB otherwise (the step constant is rounded too). x = 0 saturates to -214748.3648. ' sad], ...
    [meth; {'InputStep', 'edit', 'Input step (real value of one stored integer)', '1', {}}], ...
    sprintf(['%s\nif ~(isnumeric(InputStep) && isscalar(InputStep) && isreal(InputStep) && isfinite(InputStep) && InputStep > 0)\n' ...
    '    error(''lib_math:InputStep'', ''%%s: InputStep must be a finite scalar > 0.'', gcb);\nend\n' ...
    'LN_STEP = int32(round(log(InputStep) * 1e4));   %% ln(step) in 1e-4\n' ...
    'K_INT = uint32(round(log(2) * 1e4 * 2048)); K_FRAC = uint32(round(log(2) * 1e4 * 8));   %% ln2 * 1e4 (Q11, / 2^16 Q11 << 8)'], mi(94548)), ...
    pl1('ln', 'x', 'y'), 'off');
mf_block([L '/Ln'], 'x', '', 'IntScal_u32', 'ln_core', ln_main(), {'y', 'int32', 'NumScal0p0001_s32'}, ...
    'x (unsigned, up to 32 bits; InputStep from the mask)', 'L = log2(x) Q16 (shift-add); y = L * ln2 * 1e4 / 2^16 (Q11 constant split), + ln(InputStep) * 1e4; x = 0 -> min.', ...
    'y (NumScal0p0001_s32)');
exd = ['2^u with u = I + F / 2^16 (stored Q16, s32): F -> 2^(F / 2^16) by shift-add (r = F << 8, m = 1: ' ...
    'm = m * (1 + 2^-k) while r >= log2(1 + 2^-k)); negative u: 2^-(I + F) = 2^(-I - 1) * 2^(1 - F). ' sad];
add_masked_block([L '/Exp2'], [380 360 490 440], ['Power of two 2^u = m * 2^(e - 15): u (IntScal_s32, Q16 ' ...
    'exponent, -32768 .. 32768), mantissa m (IntScal_u16, 32768 .. 65535 = 1 .. 2), e (IntScal_s16). ' exd ...
    'm rounded from Q30 (<= 0.8 LSB); e > 32767 saturates to m = 65535, e = 32767.'], meth, mi(45426), ...
    pl2('2^u', 'u'), 'off');
mf_block([L '/Exp2'], 'u', '', 'IntScal_s32', 'exp2_core', exp_main('q16', 'mant'), {'m', 'uint16', 'IntScal_u16'; 'e', 'int16', 'IntScal_s16'}, ...
    'u (IntScal_s32, Q16 exponent)', '2^u = m * 2^(e - 15); shift-add core, see the mask description.', 'm (IntScal_u16, Q15), e (IntScal_s16)');
add_masked_block([L '/Exp2U32'], [550 360 660 440], ['Power of two as one u32: y = round(2^u * 2^16) ' ...
    '(IntScal_u32, Q16), clamped to 2^32 - 1 (u >= 16), 0 below 2^-17. ' exd 'Error <= 0.6 LSB below 1.0, ' ...
    'relative <= 8e-6 above.'], meth, mi(45426), pl1('2^u\nu32', 'u', 'y'), 'off');
mf_block([L '/Exp2U32'], 'u', '', 'IntScal_s32', 'exp2_core', exp_main('q16', 'u32'), {'y', 'uint32', 'IntScal_u32'}, ...
    'u (IntScal_s32, Q16 exponent)', 'y = round(2^u * 2^16), clamped; shift-add core.', 'y (IntScal_u32, Q16)');
exe = ['x (NumScal0p0001_s32) -> u = x * log2(e) (Q16: 9 x + (x >> 16) * 29807 + ((x AND 0xFFFF) * 29807 + ' ...
    '(x >> 16) * KR + ...) >> 16, |x| clamped to 44000), then as Exp2. '];
add_masked_block([L '/Exp'], [720 360 830 440], ['Exponential e^x = m * 2^(e - 15): mantissa m (IntScal_u16, ' ...
    'Q15) and exponent e (IntScal_s16, saturated: m = 65535, e = 32767 above, m = 32768, e = -32768 below), m <= 0.9 LSB. ' exe sad], ...
    meth, mi(45426), pl2('e^x', 'x'), 'off');
mf_block([L '/Exp'], 'x', 'NumScal0p0001_s32', 'IntScal_s32', 'exp_core', exp_main('dec', 'mant'), {'m', 'uint16', 'IntScal_u16'; 'e', 'int16', 'IntScal_s16'}, ...
    'x (NumScal0p0001_s32)', 'u = x * log2(e) (Q16, u32 constant split); e^x = 2^u = m * 2^(e - 15).', 'm (IntScal_u16, Q15), e (IntScal_s16)');
add_masked_block([L '/ExpU32'], [890 360 1000 440], ['Exponential y = round(e^x * 1e4) (NumScal0p0001_u32), ' ...
    'clamped to 429496.7295 (x >= 12.97), 0 below. ' exe 'Output = m * 625 * 2^(e - 26) (1e4 / 2^16 = 625 / 2^12). ' ...
    'Relative error <= 1.2e-5 (plus 0.5 LSB rounding). ' sad], meth, mi(45426), pl1('e^x\nu32', 'x', 'y'), 'off');
mf_block([L '/ExpU32'], 'x', 'NumScal0p0001_s32', 'IntScal_s32', 'exp_core', exp_main('dec', 'u32'), {'y', 'uint32', 'NumScal0p0001_u32'}, ...
    'x (NumScal0p0001_s32)', 'u = x * log2(e) (Q16); y = round(2^u * 1e4), clamped.', 'y (NumScal0p0001_u32)');

add_masked_block([L '/Tan'], [40 520 150 600], ['Tangent of the phase phi (IntScal_u16, 2^16 = one turn) ' ...
    '(NumScal0p0001_s32). |sin r| and |cos r| (Q15) as in SinCosLut (quarter-wave table, 256 segments), ' ...
    'q = phi >> 14: |tan| = (q odd ? c / a : a / c), rounded: (num * 1e4 + den / 2) / den (one u32 division), ' ...
    'negative for odd q. phi = 2^14 (+90 deg) -> +214748.3647, 3 * 2^14 (-90 deg) -> -214748.3647. Error <= ' ...
    '0.6 LSB + 3e-5 * (1 + tan^2) (the table error divided by the smaller of sin and cos).'], cell(0,5), ...
    sprintf(['%s\nSEG_BITS = 6; SEG_MASK = 63;   %% 256 segments of 64 phase steps\n' ...
    'T = round(sin(pi/2*(0:256)/256)*32768); T = [T, T(end)];   %% Q15; T(258) = T(257): i+1 stays in the table\n' ...
    'TAN_SCALE = 10000; TAN_MAX = 2147483647; TAN_MIN = -2147483647;'], consts), ...
    pl1('tan', 'phi', 'y_tan'), 'off');
tan_block([L '/Tan']);
save_system(L, f);   % Asin / Acos link to SqrtLut, Atan2Lut, PhaseToAngle: the library must be saved first
asd = ['x (NumScal0p0001_s16, clamped to [-1, 1]); c3 = SqrtLut(9 * (1e8 - x^2)) = round(3 * sqrt(1 - x^2) * 1e4), ' ...
    'phi = Atan2Lut(3 * x, c3), PhaseToAngle (links to those library blocks). '];
add_masked_block([L '/Asin'], [210 520 320 600], ['Arc sine (AngScal0p0001_s16, [-pi/2, pi/2]): ' asd ...
    'Error <= 1.4e-4 rad.'], cell(0,5), 'X_ONE = 10000; X_MINUS_ONE = -10000; ONE_SQ = 100000000; SCALE_SQ = 9; SCALE = 3;', ...
    pl1('asin', 'x', 'y_rad'), 'off');
asin_block([L '/Asin'], false);
add_masked_block([L '/Acos'], [380 520 490 600], ['Arc cosine (AngScal0p0001_s16, [0, pi]): pi/2 - asin(x), ' asd ...
    'Error <= 1.4e-4 rad.'], cell(0,5), ['X_ONE = 10000; X_MINUS_ONE = -10000; ONE_SQ = 100000000; SCALE_SQ = 9; SCALE = 3; ' ...
    'HALF_PI = pi/2;'], pl1('acos', 'x', 'y_rad'), 'off');
asin_block([L '/Acos'], true);

set_param(L,'Lock','on'); save_system(L, f); addFile(proj, f);

% ---- "Math" entry in lib.slx (opens lib_math)
load_system('lib'); set_param('lib','Lock','off');
e = 'lib/Math'; if getSimulinkBlockHandle(e) > 0, delete_block(e); end
add_block('built-in/Subsystem', e, 'Position',[780 60 900 140], 'OpenFcn', L, ...
    'Description',['Opens lib_math: SinCosLut, SinCosCordic, AngleToPhase, PhaseToAngle, Atan2Lut, ' ...
    'Atan2Cordic, SqrtBit, SqrtLut, RsqrtLut, RsqrtLutU32, Log2, Ln, Exp2, Exp2U32, Exp, ExpU32, Tan, Asin, Acos ' ...
    '(integer math, no libm).']);
mk = Simulink.Mask.create(e); mk.Display = 'disp(''Math\nsin, cos, tan, atan2\nsqrt, log, exp'')';
set_param('lib','Lock','on'); save_system('lib');
fprintf('%s: 19 blocks\n', L);

% ======================================================================
function sincos(b, kind)
% front: q = phi >> 14, r = phi AND 0x3FFF (u32); core: a = |sin r|, c = |cos r| (Q15);
% back: quadrant -> magnitude choice and sign
d = sincos_front(b, kind);
back(b);
note(b, 'phi (IntScal_u16, 2^16 = one turn)', [d 'q = phi >> 14: sin = (q odd ? c : a), negative for q >= 2; ' ...
    'cos = (q odd ? a : c), negative for q = 1, 2. Magnitude rounded to 1e-4 first, sign applied last.'], ...
    'y_sin, y_cos (NumScal0p0001_s16)');
end

function d = sincos_front(b, kind)
% phi -> quadrant (u32), a_mag = |sin r|, c_mag = |cos r| (fixdt(0,16,15))
put(b, 'simulink/Sources/In1', 'phi', 20, 200, 'OutDataTypeStr', 'IntScal_u16');
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'widen', 100, 200, 'OutDataTypeStr', 'IntScal_u32', 'AttributesFormatString', dtc_fmt());
put(b, 'simulink/Logic and Bit Operations/Shift Arithmetic', 'quadrant', 220, 40, 'BitShiftNumberSource','Dialog', ...
    'BitShiftDirection','Right','BitShiftNumber','14');
put(b, 'simulink/Logic and Bit Operations/Bitwise Operator', 'in_quadrant', 220, 200, 'logicop','AND','UseBitMask','on','BitMask','QUADRANT_MASK');
nl(b, 'phi/1', 'widen/1', 'phi'); nl(b, 'widen/1', 'quadrant/1', 'phi_wide'); nl(b, 'widen/1', 'in_quadrant/1', '');
if strcmp(kind, 'lut')
    put(b, 'simulink/Sources/Constant', 'quarter_turn', 220, 380, 'Value', 'QUARTER_TURN', 'OutDataTypeStr', 'IntScal_u32', 'AttributesFormatString', const_fmt());
    put(b, 'simulink/Math Operations/Sum', 'mirror', 340, 380, 'Inputs', '+-', 'IconShape', 'rectangular', 'OutDataTypeStr', 'IntScal_u32', ...
        'SaturateOnIntegerOverflow', 'off');
    nl(b, 'quarter_turn/1', 'mirror/1', 'quarter_turn'); nl(b, 'in_quadrant/1', 'mirror/2', 'r');
    lut(b, 'in_quadrant', 'r', 'a', 200); lut(b, 'mirror', 'rc', 'c', 380);
    d = ['r = phi AND 0x3FFF, rc = 2^14 - r; per angle z: i = z >> 6, f = z AND 63, m = T[i] + round((T[i+1] - T[i]) * f / 64) ' ...
         '(Q15, a = |sin r|, c = |cos r|). '];
else
    cordic(b);
    d = 'r = phi AND 0x3FFF; a = sin r, c = cos r (Q15) from the 18-iteration CORDIC (unsigned offset binary). ';
end
end

function lut(b, src, in, out, y)
% i = z >> 6, f = z AND 63, m = T[i] + round((T[i+1] - T[i]) * f / 64); T Q15 (fixdt(0,16,15))
x = 460;
put(b, 'simulink/Logic and Bit Operations/Shift Arithmetic', [in '_seg'], x, y-60, 'BitShiftNumberSource','Dialog', ...
    'BitShiftDirection','Right','BitShiftNumber','SEG_BITS');
put(b, 'simulink/Logic and Bit Operations/Bitwise Operator', [in '_frac'], x, y+60, 'logicop','AND','UseBitMask','on','BitMask','SEG_MASK');
put(b, 'simulink/Sources/Constant', [in '_one'], x, y, 'Value', '1', 'OutDataTypeStr', 'IntScal_u32', 'AttributesFormatString', const_fmt());
put(b, 'simulink/Math Operations/Sum', [in '_next'], x+100, y-30, 'Inputs', '++', 'IconShape', 'rectangular', 'OutDataTypeStr', 'IntScal_u32', ...
    'SaturateOnIntegerOverflow', 'off');
for t = {'_t0', -60; '_t1', -30}'
    add_block('simulink/Lookup Tables/Direct Lookup Table (n-D)', [b '/' out t{1}], 'Position', [x+200 y+t{2}-15 x+260 y+t{2}+15], ...
        'NumberOfTableDimensions','1','InputsSelectThisObjectFromTable','Element','TableIsInput','off', ...
        'Table','T*2^-15','TableDataTypeStr','fixdt(0,16,15)','DiagnosticForOutOfRangeInput','None');
end
put(b, 'simulink/Math Operations/Sum', [out '_slope'], x+320, y-30, 'Inputs', '+-', 'IconShape', 'rectangular', 'OutDataTypeStr', 'fixdt(0,16,15)', ...
    'SaturateOnIntegerOverflow', 'off');
put(b, 'simulink/Signal Attributes/Data Type Conversion', [in '_fq6'], x+200, y+60, 'OutDataTypeStr', 'fixdt(0,16,6)', ...
    'ConvertRealWorld', 'Stored Integer (SI)', 'AttributesFormatString', dtc_fmt());
put(b, 'simulink/Math Operations/Product', [out '_step'], x+420, y+15, 'OutDataTypeStr', 'fixdt(0,16,15)', 'RndMeth', 'Nearest', ...
    'SaturateOnIntegerOverflow', 'off');
put(b, 'simulink/Math Operations/Sum', [out '_mag'], x+520, y-15, 'Inputs', '++', 'IconShape', 'rectangular', 'OutDataTypeStr', 'fixdt(0,16,15)', ...
    'SaturateOnIntegerOverflow', 'off');
nl(b, [src '/1'], [in '_seg/1'], in); nl(b, [src '/1'], [in '_frac/1'], '');
nl(b, [in '_seg/1'], [out '_t0/1'], [in '_i']); nl(b, [in '_seg/1'], [in '_next/1'], '');
nl(b, [in '_one/1'], [in '_next/2'], [in '_one']); nl(b, [in '_next/1'], [out '_t1/1'], [in '_i_next']);
nl(b, [out '_t1/1'], [out '_slope/1'], [out '_t1']); nl(b, [out '_t0/1'], [out '_slope/2'], [out '_t0']);
nl(b, [in '_frac/1'], [in '_fq6/1'], [in '_f']); nl(b, [out '_slope/1'], [out '_step/1'], [out '_dt']);
nl(b, [in '_fq6/1'], [out '_step/2'], [in '_f_q6']); nl(b, [out '_t0/1'], [out '_mag/1'], '');
nl(b, [out '_step/1'], [out '_mag/2'], [out '_interp']);
end

function cordic(b)
put(b, 'simulink/User-Defined Functions/MATLAB Function', 'cordic_core', 460, 200);
ch = sfroot().find('-isa','Stateflow.EMChart','Path',[b '/cordic_core']);
ch.Script = cordic_code(); ch.SaturateOnIntegerOverflow = false;
ch.Inputs(1).DataType = 'uint32'; for k = 1:2, ch.Outputs(k).DataType = 'uint16'; end
for o = {'a', 'sin_r', 1, 170; 'c', 'cos_r', 2, 230}'
    put(b, 'simulink/Signal Attributes/Data Type Conversion', [o{1} '_mag'], 1000, o{4}, 'OutDataTypeStr', 'fixdt(0,16,15)', ...
        'ConvertRealWorld', 'Stored Integer (SI)', 'AttributesFormatString', dtc_fmt());
    nl(b, sprintf('cordic_core/%d', o{3}), [o{1} '_mag/1'], o{2});
end
nl(b, 'in_quadrant/1', 'cordic_core/1', 'r');
end

function back(b)
% a = |sin r|, c = |cos r| (Q15): sin = q odd ? c : a, negative for q >= 2; cos = q odd ? a : c,
% negative for q = 1, 2 (bit0 XOR bit1)
X = 1200;
put(b, 'simulink/Logic and Bit Operations/Bitwise Operator', 'q_bit0', X, 40, 'logicop','AND','UseBitMask','on','BitMask','1');
put(b, 'simulink/Logic and Bit Operations/Bitwise Operator', 'q_bit1', X, -40, 'logicop','AND','UseBitMask','on','BitMask','2');
put(b, 'simulink/Logic and Bit Operations/Shift Arithmetic', 'q_hi', X+100, -40, 'BitShiftNumberSource','Dialog','BitShiftDirection','Right','BitShiftNumber','1');
put(b, 'simulink/Logic and Bit Operations/Bitwise Operator', 'q_xor', X+200, 0, 'logicop','XOR','UseBitMask','off','NumInputPorts','2');
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'q_odd', X+300, 80, 'OutDataTypeStr', 'boolean', 'AttributesFormatString', dtc_fmt());
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'sin_neg', X+300, -40, 'OutDataTypeStr', 'boolean', 'AttributesFormatString', dtc_fmt());
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'cos_neg', X+300, 0, 'OutDataTypeStr', 'boolean', 'AttributesFormatString', dtc_fmt());
nl(b, 'quadrant/1', 'q_bit0/1', 'q'); nl(b, 'quadrant/1', 'q_bit1/1', '');
nl(b, 'q_bit1/1', 'q_hi/1', 'q_b1'); nl(b, 'q_hi/1', 'q_xor/1', 'q_hi'); nl(b, 'q_bit0/1', 'q_xor/2', 'q_b0');
nl(b, 'q_bit0/1', 'q_odd/1', ''); nl(b, 'q_hi/1', 'sin_neg/1', ''); nl(b, 'q_xor/1', 'cos_neg/1', 'q_mid');
for o = {'sin', 1, 'c', 'a', 'sin_neg', 160; 'cos', 2, 'a', 'c', 'cos_neg', 360}'
    [nm, k, m1, m3, ng, y] = o{:};
    sw = [nm '_mag']; c = [nm '_pos']; n = [nm '_negate']; s = [nm '_signed']; op = ['y_' nm];
    add_block('simulink/Signal Routing/Switch', [b '/' sw], 'Position', [X+400 y X+450 y+80], 'Criteria', 'u2 ~= 0', 'AttributesFormatString', sw_fmt());
    put(b, 'simulink/Signal Attributes/Data Type Conversion', c, X+520, y+40, 'OutDataTypeStr', 'NumScal0p0001_s16', 'RndMeth', 'Nearest', ...
        'AttributesFormatString', dtc_fmt());
    put(b, 'simulink/Math Operations/Unary Minus', n, X+620, y+100, 'SaturateOnIntegerOverflow', 'off');
    add_block('simulink/Signal Routing/Switch', [b '/' s], 'Position', [X+720 y X+770 y+80], 'Criteria', 'u2 ~= 0', 'AttributesFormatString', sw_fmt());
    put(b, 'simulink/Sinks/Out1', op, X+860, y+40, 'Port', num2str(k));
    nl(b, [m1 '_mag/1'], [sw '/1'], [m1 '_q15']); nl(b, 'q_odd/1', [sw '/2'], 'q_is_odd'); nl(b, [m3 '_mag/1'], [sw '/3'], [m3 '_q15']);
    nl(b, [sw '/1'], [c '/1'], [nm '_q15']); nl(b, [c '/1'], [n '/1'], [nm '_abs']); nl(b, [n '/1'], [s '/1'], [nm '_minus']);
    nl(b, [ng '/1'], [s '/2'], ng); nl(b, [c '/1'], [s '/3'], ''); nl(b, [s '/1'], [op '/1'], op);
end
end

function angle_to_phase(b)
% u = x + 32768 (stored integers, 0 .. 65535), phi = (u + ((u*45128 + 1296272) >> 20) + 31357) AND 0xFFFF
u32 = {'OutDataTypeStr', 'IntScal_u32', 'SaturateOnIntegerOverflow', 'off'};
cst = @(nm, v, t, x, y) put(b, 'simulink/Sources/Constant', nm, x, y, 'Value', v, 'OutDataTypeStr', t, 'AttributesFormatString', const_fmt());
put(b, 'simulink/Sources/In1', 'x_rad', 20, 100, 'OutDataTypeStr', 'AngScal0p0001_s16');
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'x_si', 100, 100, 'OutDataTypeStr', 'IntScal_s32', ...
    'ConvertRealWorld', 'Stored Integer (SI)', 'AttributesFormatString', dtc_fmt());
cst('offset_si', 'OFFSET_SI', 'IntScal_s32', 100, 180);
put(b, 'simulink/Math Operations/Sum', 'shift_up', 200, 120, 'Inputs', '++', 'IconShape', 'rectangular', 'OutDataTypeStr', 'IntScal_s32', ...
    'SaturateOnIntegerOverflow', 'off');
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'u_wide', 300, 120, 'OutDataTypeStr', 'IntScal_u32', 'AttributesFormatString', dtc_fmt());
cst('k_frac', 'K_FRAC', 'IntScal_u32', 300, 220);
put(b, 'simulink/Math Operations/Product', 'scale_frac', 400, 200, u32{:});
cst('k_round', 'K_ROUND', 'IntScal_u32', 400, 280);
put(b, 'simulink/Math Operations/Sum', 'add_round', 500, 220, 'Inputs', '++', 'IconShape', 'rectangular', u32{:});
put(b, 'simulink/Logic and Bit Operations/Shift Arithmetic', 'frac_part', 600, 220, 'BitShiftNumberSource','Dialog', ...
    'BitShiftDirection','Right','BitShiftNumber','K_SHIFT');
cst('phase_offset', 'PHASE_OFFSET', 'IntScal_u32', 600, 300);
put(b, 'simulink/Math Operations/Sum', 'add_frac', 700, 140, 'Inputs', '++', 'IconShape', 'rectangular', u32{:});
put(b, 'simulink/Math Operations/Sum', 'add_offset', 760, 160, 'Inputs', '++', 'IconShape', 'rectangular', u32{:});
put(b, 'simulink/Logic and Bit Operations/Bitwise Operator', 'wrap', 860, 160, 'logicop','AND','UseBitMask','on','BitMask','PHASE_MASK');
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'narrow', 960, 160, 'OutDataTypeStr', 'IntScal_u16', 'AttributesFormatString', dtc_fmt());
put(b, 'simulink/Sinks/Out1', 'phi', 1060, 160);
nl(b, 'x_rad/1', 'x_si/1', 'x_rad'); nl(b, 'x_si/1', 'shift_up/1', 'x_stored'); nl(b, 'offset_si/1', 'shift_up/2', 'offset_si');
nl(b, 'shift_up/1', 'u_wide/1', 'u_s32'); nl(b, 'u_wide/1', 'scale_frac/1', 'u'); nl(b, 'k_frac/1', 'scale_frac/2', 'k_frac');
nl(b, 'scale_frac/1', 'add_round/1', 'u_k'); nl(b, 'k_round/1', 'add_round/2', 'k_round'); nl(b, 'add_round/1', 'frac_part/1', 'u_k_rounded');
nl(b, 'u_wide/1', 'add_frac/1', ''); nl(b, 'frac_part/1', 'add_frac/2', 'u_k_frac');
nl(b, 'add_frac/1', 'add_offset/1', 'u_scaled'); nl(b, 'phase_offset/1', 'add_offset/2', 'phase_offset');
nl(b, 'add_offset/1', 'wrap/1', 'phi_wide'); nl(b, 'wrap/1', 'narrow/1', 'phi_u32'); nl(b, 'narrow/1', 'phi/1', 'phi');
note(b, 'x_rad (AngScal0p0001_s16)', ['u = x + 32768 (stored integers), phi = (u + ((u * 45128 + 1296272) >> 20) + 31357) AND 0xFFFF ' ...
    '= round(x * 2^16 / (2*pi)) mod 2^16 within 0.53 LSB; all u32, largest intermediate 2.96e9.'], 'phi (IntScal_u16, 2^16 = one turn)');
end

function phase_to_angle(b)
% neg = phi >> 15, m = neg ? 2^16 - phi : phi, r = m - ((m * 43266 + 529996) >> 20), y = neg ? -r : r
u32 = {'OutDataTypeStr', 'IntScal_u32', 'SaturateOnIntegerOverflow', 'off'};
cst = @(nm, v, t, x, y) put(b, 'simulink/Sources/Constant', nm, x, y, 'Value', v, 'OutDataTypeStr', t, 'AttributesFormatString', const_fmt());
put(b, 'simulink/Sources/In1', 'phi', 20, 100, 'OutDataTypeStr', 'IntScal_u16');
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'widen', 100, 100, 'OutDataTypeStr', 'IntScal_u32', 'AttributesFormatString', dtc_fmt());
put(b, 'simulink/Logic and Bit Operations/Shift Arithmetic', 'phase_hi', 220, 20, 'BitShiftNumberSource','Dialog', ...
    'BitShiftDirection','Right','BitShiftNumber','SIGN_SHIFT');
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'is_neg', 320, 20, 'OutDataTypeStr', 'boolean', 'AttributesFormatString', dtc_fmt());
cst('full_turn', 'FULL_TURN', 'IntScal_u32', 220, 180);
put(b, 'simulink/Math Operations/Sum', 'mirror', 320, 160, 'Inputs', '+-', 'IconShape', 'rectangular', u32{:});
add_block('simulink/Signal Routing/Switch', [b '/turn_mag'], 'Position', [420 80 470 200], 'Criteria', 'u2 ~= 0', 'AttributesFormatString', sw_fmt());
cst('k_frac', 'K_FRAC', 'IntScal_u32', 520, 220);
put(b, 'simulink/Math Operations/Product', 'scale_frac', 620, 200, u32{:});
cst('k_round', 'K_ROUND', 'IntScal_u32', 620, 280);
put(b, 'simulink/Math Operations/Sum', 'add_round', 720, 220, 'Inputs', '++', 'IconShape', 'rectangular', u32{:});
put(b, 'simulink/Logic and Bit Operations/Shift Arithmetic', 'frac_part', 820, 220, 'BitShiftNumberSource','Dialog', ...
    'BitShiftDirection','Right','BitShiftNumber','K_SHIFT');
put(b, 'simulink/Math Operations/Sum', 'rad_mag', 920, 140, 'Inputs', '+-', 'IconShape', 'rectangular', u32{:});
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'rad_pos', 1020, 140, 'OutDataTypeStr', 'AngScal0p0001_s16', ...
    'ConvertRealWorld', 'Stored Integer (SI)', 'AttributesFormatString', dtc_fmt());
put(b, 'simulink/Math Operations/Unary Minus', 'rad_negate', 1120, 200, 'SaturateOnIntegerOverflow', 'off');
add_block('simulink/Signal Routing/Switch', [b '/rad_signed'], 'Position', [1220 80 1270 200], 'Criteria', 'u2 ~= 0', 'AttributesFormatString', sw_fmt());
put(b, 'simulink/Sinks/Out1', 'y_rad', 1340, 140);
nl(b, 'phi/1', 'widen/1', 'phi'); nl(b, 'widen/1', 'phase_hi/1', 'phi_wide'); nl(b, 'phase_hi/1', 'is_neg/1', 'phi_bit15');
nl(b, 'full_turn/1', 'mirror/1', 'full_turn'); nl(b, 'widen/1', 'mirror/2', ''); nl(b, 'mirror/1', 'turn_mag/1', 'phi_mirrored');
nl(b, 'is_neg/1', 'turn_mag/2', 'phi_neg'); nl(b, 'widen/1', 'turn_mag/3', '');
nl(b, 'turn_mag/1', 'scale_frac/1', 'm'); nl(b, 'k_frac/1', 'scale_frac/2', 'k_frac'); nl(b, 'scale_frac/1', 'add_round/1', 'm_k');
nl(b, 'k_round/1', 'add_round/2', 'k_round'); nl(b, 'add_round/1', 'frac_part/1', 'm_k_rounded');
nl(b, 'turn_mag/1', 'rad_mag/1', ''); nl(b, 'frac_part/1', 'rad_mag/2', 'm_k_frac'); nl(b, 'rad_mag/1', 'rad_pos/1', 'r_u32');
nl(b, 'rad_pos/1', 'rad_negate/1', 'r_rad'); nl(b, 'rad_negate/1', 'rad_signed/1', 'r_minus'); nl(b, 'is_neg/1', 'rad_signed/2', '');
nl(b, 'rad_pos/1', 'rad_signed/3', ''); nl(b, 'rad_signed/1', 'y_rad/1', 'y_rad');
note(b, 'phi (IntScal_u16, 2^16 = one turn)', ['neg = phi >= 2^15, m = neg ? 2^16 - phi : phi, r = m - ((m * 43266 + 529996) >> 20) ' ...
    '= round(m * 2*pi / 2^16 / 1e-4) within 0.505 LSB; y = neg ? -r : r.'], 'y_rad (AngScal0p0001_s16, [-pi, pi))');
end

function atan2_block(b, kind)
% front: |x|, |y|, signs, octant fold; core: a = atan(num/den) (phase * 2^G); back: unfold, round, sign
u32 = {'OutDataTypeStr', 'IntScal_u32', 'SaturateOnIntegerOverflow', 'off'};
cst = @(nm, v, t, x, y) put(b, 'simulink/Sources/Constant', nm, x, y, 'Value', v, 'OutDataTypeStr', t, 'AttributesFormatString', const_fmt());
for v = {'y', 1, 100; 'x', 2, 300}'
    [n, k, yy] = v{:};
    put(b, 'simulink/Sources/In1', n, 20, yy, 'Port', num2str(k));
    put(b, 'simulink/Signal Attributes/Data Type Conversion', [n '_si'], 100, yy, 'OutDataTypeStr', 'IntScal_s32', ...
        'ConvertRealWorld', 'Stored Integer (SI)', 'AttributesFormatString', dtc_fmt());
    put(b, 'simulink/Math Operations/Abs', [n '_abs'], 200, yy, 'OutDataTypeStr', 'IntScal_s32', 'SaturateOnIntegerOverflow', 'off');
    put(b, 'simulink/Signal Attributes/Data Type Conversion', ['a' n], 300, yy, 'OutDataTypeStr', 'IntScal_u32', 'AttributesFormatString', dtc_fmt());
    % x < 0  <=>  |x| - x ~= 0 (no relational block, no sign bit of a signed value)
    put(b, 'simulink/Math Operations/Sum', [n '_diff'], 300, yy+70, 'Inputs', '+-', 'IconShape', 'rectangular', ...
        'OutDataTypeStr', 'IntScal_s32', 'SaturateOnIntegerOverflow', 'off');
    put(b, 'simulink/Signal Attributes/Data Type Conversion', [n '_neg'], 400, yy+70, 'OutDataTypeStr', 'boolean', 'AttributesFormatString', dtc_fmt());
    nl(b, [n '/1'], [n '_si/1'], n); nl(b, [n '_si/1'], [n '_abs/1'], [n '_s32']); nl(b, [n '_abs/1'], ['a' n '/1'], [n '_mag']);
    nl(b, [n '_abs/1'], [n '_diff/1'], ''); nl(b, [n '_si/1'], [n '_diff/2'], ''); nl(b, [n '_diff/1'], [n '_neg/1'], [n '_twice_neg']);
end
mm = {'OutDataTypeStr', 'IntScal_u32', 'Inputs', '2', 'AttributesFormatString', ...
    sprintf('%%<Function>, same DT: %%<InputSameDT>\nlock: %%<LockScale>, %%<RndMeth>\nZC: %%<ZeroCross>, Ts = %%<SampleTime>')};
put(b, 'simulink/Math Operations/MinMax', 'num', 450, 120, 'Function', 'min', mm{:});
put(b, 'simulink/Math Operations/MinMax', 'den', 450, 220, 'Function', 'max', mm{:});
put(b, 'simulink/Math Operations/Sum', 'swap_diff', 560, 300, 'Inputs', '+-', 'IconShape', 'rectangular', u32{:});
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'swapped', 660, 300, 'OutDataTypeStr', 'boolean', 'AttributesFormatString', dtc_fmt());
cst('den_min', '1', 'IntScal_u32', 450, 300);
put(b, 'simulink/Math Operations/MinMax', 'den_nz', 560, 220, 'Function', 'max', mm{:});
nl(b, 'ay/1', 'num/1', 'ay'); nl(b, 'ax/1', 'num/2', 'ax'); nl(b, 'ay/1', 'den/1', ''); nl(b, 'ax/1', 'den/2', '');
nl(b, 'den/1', 'swap_diff/1', 'den_raw'); nl(b, 'ax/1', 'swap_diff/2', ''); nl(b, 'swap_diff/1', 'swapped/1', 'den_minus_ax');
nl(b, 'den/1', 'den_nz/1', ''); nl(b, 'den_min/1', 'den_nz/2', 'den_min');
if strcmp(kind, 'lut')
    G = 2;
    put(b, 'simulink/Logic and Bit Operations/Shift Arithmetic', 'num_q16', 680, 120, 'BitShiftNumberSource','Dialog', ...
        'BitShiftDirection','Left','BitShiftNumber','T_SHIFT');
    put(b, 'simulink/Logic and Bit Operations/Shift Arithmetic', 'den_half', 680, 200, 'BitShiftNumberSource','Dialog', ...
        'BitShiftDirection','Right','BitShiftNumber','1');
    put(b, 'simulink/Math Operations/Sum', 'num_rnd', 780, 150, 'Inputs', '++', 'IconShape', 'rectangular', u32{:});
    put(b, 'simulink/Math Operations/Product', 'ratio', 880, 180, 'Inputs', '*/', 'RndMeth', 'Floor', u32{:});
    put(b, 'simulink/Logic and Bit Operations/Shift Arithmetic', 't_seg', 980, 120, 'BitShiftNumberSource','Dialog', ...
        'BitShiftDirection','Right','BitShiftNumber','SEG_BITS');
    put(b, 'simulink/Logic and Bit Operations/Bitwise Operator', 't_frac', 980, 260, 'logicop','AND','UseBitMask','on','BitMask','SEG_MASK');
    cst('t_one', '1', 'IntScal_u32', 980, 190);
    put(b, 'simulink/Math Operations/Sum', 't_next', 1080, 160, 'Inputs', '++', 'IconShape', 'rectangular', u32{:});
    for t = {'a_t0', 120; 'a_t1', 170}'
        add_block('simulink/Lookup Tables/Direct Lookup Table (n-D)', [b '/' t{1}], 'Position', [1180 t{2}-15 1240 t{2}+15], ...
            'NumberOfTableDimensions','1','InputsSelectThisObjectFromTable','Element','TableIsInput','off', ...
            'Table','A*2^-2','TableDataTypeStr','fixdt(0,16,2)','DiagnosticForOutOfRangeInput','None');
    end
    put(b, 'simulink/Math Operations/Sum', 'a_slope', 1280, 150, 'Inputs', '+-', 'IconShape', 'rectangular', 'OutDataTypeStr', 'fixdt(0,16,2)', ...
        'SaturateOnIntegerOverflow', 'off');
    put(b, 'simulink/Signal Attributes/Data Type Conversion', 't_fq9', 1180, 260, 'OutDataTypeStr', 'fixdt(0,16,9)', ...
        'ConvertRealWorld', 'Stored Integer (SI)', 'AttributesFormatString', dtc_fmt());
    put(b, 'simulink/Math Operations/Product', 'a_inc', 1380, 210, 'OutDataTypeStr', 'fixdt(0,16,2)', 'RndMeth', 'Nearest', ...
        'SaturateOnIntegerOverflow', 'off');
    put(b, 'simulink/Math Operations/Sum', 'a_oct', 1480, 150, 'Inputs', '++', 'IconShape', 'rectangular', 'OutDataTypeStr', 'fixdt(0,16,2)', ...
        'SaturateOnIntegerOverflow', 'off');
    put(b, 'simulink/Signal Attributes/Data Type Conversion', 'a_g', 1580, 150, 'OutDataTypeStr', 'fixdt(0,32,2)', 'AttributesFormatString', dtc_fmt());
    nl(b, 'num/1', 'num_q16/1', 'num'); nl(b, 'den_nz/1', 'den_half/1', 'den_nz'); nl(b, 'num_q16/1', 'num_rnd/1', 'num_shifted');
    nl(b, 'den_half/1', 'num_rnd/2', 'den_half'); nl(b, 'num_rnd/1', 'ratio/1', 'num_rounding'); nl(b, 'den_nz/1', 'ratio/2', '');
    nl(b, 'ratio/1', 't_seg/1', 't_q16'); nl(b, 'ratio/1', 't_frac/1', ''); nl(b, 't_seg/1', 'a_t0/1', 't_i'); nl(b, 't_seg/1', 't_next/1', '');
    nl(b, 't_one/1', 't_next/2', 't_one'); nl(b, 't_next/1', 'a_t1/1', 't_i_next');
    nl(b, 'a_t1/1', 'a_slope/1', 'a1'); nl(b, 'a_t0/1', 'a_slope/2', 'a0'); nl(b, 't_frac/1', 't_fq9/1', 't_f');
    nl(b, 'a_slope/1', 'a_inc/1', 'a_dt'); nl(b, 't_fq9/1', 'a_inc/2', 't_f_q9'); nl(b, 'a_t0/1', 'a_oct/1', '');
    nl(b, 'a_inc/1', 'a_oct/2', 'a_interp'); nl(b, 'a_oct/1', 'a_g/1', 'a_octant');
    d = ['t = round(num * 2^16 / den) (den >= 1), i = t >> 9, f = t AND 511, a = A[i] + round((A[i+1] - A[i]) * f / 512) ' ...
         '(A: atan in quarter phase steps). '];
else
    G = 16;
    put(b, 'simulink/User-Defined Functions/MATLAB Function', 'cordic_core', 800, 170);
    ch = sfroot().find('-isa','Stateflow.EMChart','Path',[b '/cordic_core']);
    ch.Script = cordic_atan_code(); ch.SaturateOnIntegerOverflow = false;
    for k = 1:2, ch.Inputs(k).DataType = 'uint32'; end
    ch.Outputs(1).DataType = 'uint32';
    put(b, 'simulink/Signal Attributes/Data Type Conversion', 'a_g', 1000, 170, 'OutDataTypeStr', 'fixdt(0,32,16)', ...
        'ConvertRealWorld', 'Stored Integer (SI)', 'AttributesFormatString', dtc_fmt());
    nl(b, 'num/1', 'cordic_core/1', 'num'); nl(b, 'den_nz/1', 'cordic_core/2', 'den_nz'); nl(b, 'cordic_core/1', 'a_g/1', 'a_turn32');
    d = 'a = atan(num / den) from the 16-iteration vectoring CORDIC (2^32 = one turn, read as phase * 2^16). ';
end
% back: a (fixdt(0,32,G) phase) -> swapped: 2^14 - a, x < 0: 2^15 - a, round, y < 0: (2^16 - a) AND 0xFFFF
X = 1700; ty = sprintf('fixdt(0,32,%d)', G);
for s = {'quarter_turn', 'QUARTER_TURN', 'mirror_q', 'sel_swap', 'swapped', 'a_g', 60; ...
         'half_turn', 'HALF_TURN', 'mirror_h', 'sel_xneg', 'x_neg', 'sel_swap', 260}'
    [cn, cv, mn, sn, ctl, src, yy] = s{:};
    cst(cn, cv, ty, X, yy-40);
    put(b, 'simulink/Math Operations/Sum', mn, X+100, yy, 'Inputs', '+-', 'IconShape', 'rectangular', 'OutDataTypeStr', ty, ...
        'AccumDataTypeStr', ty, 'SaturateOnIntegerOverflow', 'off');
    add_block('simulink/Signal Routing/Switch', [b '/' sn], 'Position', [X+200 yy-20 X+250 yy+60], 'Criteria', 'u2 ~= 0', 'AttributesFormatString', sw_fmt());
    nl(b, [cn '/1'], [mn '/1'], cn); nl(b, [src '/1'], [mn '/2'], ''); nl(b, [mn '/1'], [sn '/1'], [mn '_out']);
    nl(b, [ctl '/1'], [sn '/2'], ''); nl(b, [src '/1'], [sn '/3'], '');
    X = X + 350;
end
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'a_round', X, 260, 'OutDataTypeStr', 'IntScal_u32', 'RndMeth', 'Nearest', ...
    'AttributesFormatString', dtc_fmt());
cst('full_turn', 'FULL_TURN', 'IntScal_u32', X, 180);
put(b, 'simulink/Math Operations/Sum', 'negate_turn', X+100, 220, 'Inputs', '+-', 'IconShape', 'rectangular', u32{:});
put(b, 'simulink/Logic and Bit Operations/Bitwise Operator', 'wrap', X+200, 220, 'logicop','AND','UseBitMask','on','BitMask','PHASE_MASK');
add_block('simulink/Signal Routing/Switch', [b '/sel_yneg'], 'Position', [X+300 200 X+350 280], 'Criteria', 'u2 ~= 0', 'AttributesFormatString', sw_fmt());
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'narrow', X+400, 240, 'OutDataTypeStr', 'IntScal_u16', 'AttributesFormatString', dtc_fmt());
put(b, 'simulink/Sinks/Out1', 'phi', X+500, 240);
nl(b, 'sel_xneg/1', 'a_round/1', ''); nl(b, 'full_turn/1', 'negate_turn/1', 'full_turn'); nl(b, 'a_round/1', 'negate_turn/2', 'a_phase');
nl(b, 'negate_turn/1', 'wrap/1', 'a_neg_raw'); nl(b, 'wrap/1', 'sel_yneg/1', 'a_neg'); nl(b, 'y_neg/1', 'sel_yneg/2', '');
nl(b, 'a_round/1', 'sel_yneg/3', ''); nl(b, 'sel_yneg/1', 'narrow/1', 'phi_u32'); nl(b, 'narrow/1', 'phi/1', 'phi');
for s = {'sel_swap', 'a_unswapped'; 'sel_xneg', 'a_half'}'
    lh = get_param([b '/' s{1}], 'LineHandles'); set_param(lh.Outport, 'Name', s{2});
end
note(b, 'y, x (same 16-bit signed type, any scaling)', ['num = min(|x|, |y|), den = max(|x|, |y|); ' d ...
    'swapped (|y| > |x|): a = 2^14 - a; x < 0: a = 2^15 - a; rounded to the phase LSB; y < 0: phi = (2^16 - a) AND 0xFFFF.'], ...
    'phi (IntScal_u16, 2^16 = one turn)');
end

function s = cordic_atan_code()
s = strjoin({
'function a = cordic_core(num, den)'
'%#codegen'
'% Overview        : first-octant angle atan(num / den) by vectoring-mode CORDIC'
'%                   (16 iterations), shift and add only, no multiplication or division.'
'% Processing      : x = den << 13, y = num << 13 are rotated towards y = 0; y and the angle'
'%                   are kept in offset binary (value + 2^30, uint32), so the arithmetic'
'%                   shift of y is (Y >> it) - (2^30 >> it); x stays positive. Every sum'
'%                   stays within 0 .. 2^32-1.'
'% Arguments       : num   - smaller of |x|, |y| (0 .. 32768), uint32'
'%                   den   - larger of |x|, |y| (1 .. 32768, den >= num), uint32'
'% Return value    : a     - atan(num / den), 2^32 = one turn (0 .. 2^29), uint32'
'% Change history  : 2026-12-04 first version (lib_math)'
'ANG = uint32([536870912 316933406 167458907 85004756 42667331 21354465 10679838 ...'
'    5340245 2670163 1335087 667544 333772 166886 83443 41722 20861]);   % atan(2^-it), 2^32 = one turn'
'BIAS = uint32(1073741824);                  % 2^30'
'xv = den * uint32(8192);'
'yv = num * uint32(8192) + BIAS;'
'zr = BIAS;'
'for it = uint32(0):uint32(15)'
'    xs = bitsra(xv, it);'
'    ys = bitsra(yv, it);'
'    bs = bitsra(BIAS, it);'
'    k = it + uint32(1);'
'    ang = ANG(k);'
'    if yv >= BIAS                           % y >= 0: rotate clockwise'
'        xv = (xv + ys) - bs;                % x + y * 2^-it'
'        yv = yv - xs;                       % y - x * 2^-it'
'        zr = zr + ang;'
'    else                                    % rotate counterclockwise'
'        xv = (xv + bs) - ys;                % x - y * 2^-it'
'        yv = yv + xs;'
'        zr = zr - ang;'
'    end'
'end'
'a = uint32(0);'
'if zr > BIAS'
'    a = zr - BIAS;'
'end'
'end'}, newline);
end

function s = cordic_code()
s = strjoin({
'function [sin_r, cos_r] = cordic_core(r)'
'%#codegen'
'% Overview        : sin and cos of a first-quadrant angle by rotation-mode CORDIC'
'%                   (18 iterations), shift and add only, no multiplication.'
'% Processing      : x, y and the angle residual are kept in offset binary (value + bias,'
'%                   uint32), so the arithmetic shift of a signed value is the unsigned'
'%                   shift (X >> it) - (B >> it) (exact: the bias is a multiple of 2^it).'
'%                   Every sum adds before it subtracts: no intermediate leaves 0 .. 2^32-1.'
'% Arguments       : r     - angle, 0 .. 16384 = 0 .. pi/2 (2^14 = quarter turn), uint32'
'% Return value    : sin_r - sine of r, Q15 (0 .. 32768), uint16'
'%                   cos_r - cosine of r, Q15 (0 .. 32768), uint16'
'% Change history  : 2026-12-04 first version (lib_math)'
'ANG = uint32([536870912 316933406 167458907 85004756 42667331 21354465 10679838 ...'
'    5340245 2670163 1335087 667544 333772 166886 83443 41722 20861 10430 5215]);  % atan(2^-it), 2^32 = one turn'
'XBIAS = uint32(1073741824);                 % 2^30: bias of x and y (1.0 = 2^29)'
'ZBIAS = uint32(2147483648);                 % 2^31: bias of the angle residual'
'x = uint32(1399758261);                     % XBIAS + round(K * 2^29), K = CORDIC gain (18 iterations)'
'y = XBIAS;'
'zr = ZBIAS + r * uint32(65536);             % quarter turn 2^14 -> 2^30'
'for it = uint32(0):uint32(17)'
'    xs = bitsra(x, it);'
'    ys = bitsra(y, it);'
'    bs = bitsra(XBIAS, it);'
'    k = it + uint32(1);'
'    ang = ANG(k);'
'    if zr >= ZBIAS                          % residual >= 0: rotate counterclockwise'
'        x = (x + bs) - ys;                  % x - y * 2^-it'
'        y = (y + xs) - bs;                  % y + x * 2^-it'
'        zr = zr - ang;'
'    else                                    % rotate clockwise'
'        x = (x + ys) - bs;'
'        y = (y + bs) - xs;'
'        zr = zr + ang;'
'    end'
'end'
'sin_r = to_q15(y, XBIAS);'
'cos_r = to_q15(x, XBIAS);'
'end'
''
'function v = to_q15(w, bias)'
'% offset binary, 1.0 = 2^29 -> Q15 magnitude, rounded, clamped to 0 .. 32768'
'd = uint32(0);'
'if w > bias'
'    d = w - bias;'
'end'
'v32 = bitsra(d + uint32(8192), uint32(14));'
'v = uint16(32768);'
'if v32 < uint32(32768)'
'    v = uint16(v32);'
'end'
'end'}, newline);
end

function sqrt_bit(b)
% x -> stored integer fixdt(0, WL, 0) (uint16 / uint32) -> digit-by-digit core -> y
put(b, 'simulink/Sources/In1', 'x', 20, 100);
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'x_si', 120, 100, 'OutDataTypeStr', 'fixdt(0,WL,0)', ...
    'ConvertRealWorld', 'Stored Integer (SI)', 'AttributesFormatString', dtc_fmt());
put(b, 'simulink/User-Defined Functions/MATLAB Function', 'isqrt_core', 260, 100);
ch = sfroot().find('-isa','Stateflow.EMChart','Path',[b '/isqrt_core']);
ch.Script = isqrt_code(); ch.SaturateOnIntegerOverflow = false; ch.Outputs(1).DataType = 'uint16';
for v = {'NSTEPS', 'BIT0'}
    dd = ch.find('-isa', 'Stateflow.Data', 'Name', v{1}); dd.Scope = 'Parameter'; dd.Tunable = false; dd.DataType = 'uint32';
end
put(b, 'simulink/Sinks/Out1', 'y', 400, 100);
nl(b, 'x/1', 'x_si/1', 'x'); nl(b, 'x_si/1', 'isqrt_core/1', 'x_int'); nl(b, 'isqrt_core/1', 'y/1', 'y');
note(b, 'x (unsigned, 16 or 32 bits as set in the mask, any scaling)', ['n = 8 or 16 steps, bit = 4^(n-1) .. 1: ' ...
    't = root + bit, root >>= 1, if rem >= t: rem -= t, root += bit; y = root + (rem > root), clamped to 65535.'], ...
    'y (IntScal_u16) = round(sqrt(x))');
end

function s = isqrt_code()
s = strjoin({
'function y = isqrt_core(x, NSTEPS, BIT0)'
'%#codegen'
'% Overview        : rounded square root of an unsigned integer, digit by digit (restoring'
'%                   method), one result bit per step, no multiplication.'
'% Processing      : bit = 4^(n-1) .. 1 (n = NSTEPS = 8 for uint16, 16 for uint32, from the'
'%                   mask, non-tunable); t = root + bit, root >>= 1, if rem >= t:'
'%                   rem -= t, root += bit. Rounded up when rem > root (x > root^2 + root),'
'%                   clamped to 65535 (only x >= 4294901761). All uint32, no overflow.'
'% Arguments       : x     - radicand, uint16 or uint32'
'%                   NSTEPS - number of steps, 8 or 16 (parameter)'
'%                   BIT0  - first bit, 4^(NSTEPS-1) (parameter)'
'% Return value    : y     - round(sqrt(x)), uint16'
'% Change history  : 2026-12-04 first version (lib_math)'
'bt = BIT0;'
'rem32 = uint32(x);'
'root = uint32(0);'
'for it = uint32(1):NSTEPS'
'    t = root + bt;'
'    root = bitsra(root, uint32(1));'
'    if rem32 >= t'
'        rem32 = rem32 - t;'
'        root = root + bt;'
'    end'
'    bt = bitsra(bt, uint32(2));'
'end'
'y32 = root;'
'if rem32 > root'
'    y32 = root + uint32(1);'
'end'
'y = uint16(65535);'
'if y32 < uint32(65535)'
'    y = uint16(y32);'
'end'
'end'}, newline);
end

function normalise(b)
% x -> u32, x1 = max(x, 1); 4 stages s = 16, 8, 4, 2: if (xn >> (32 - s)) == 0: xn = (xn AND (2^(32-s)-1)) << s,
% h += s/2. Then xn in [2^30, 2^32), h = 0 .. 15; i = (xn >> SEG_SHIFT) - SEG_BASE, f = (xn >> FRAC_SHIFT) AND 0xFFFF
u32 = {'OutDataTypeStr', 'IntScal_u32', 'SaturateOnIntegerOverflow', 'off'};
cst = @(nm, v, x, y) put(b, 'simulink/Sources/Constant', nm, x, y, 'Value', v, 'OutDataTypeStr', 'IntScal_u32', 'AttributesFormatString', const_fmt());
mm = {'OutDataTypeStr', 'IntScal_u32', 'Inputs', '2', 'AttributesFormatString', ...
    sprintf('%%<Function>, same DT: %%<InputSameDT>\nlock: %%<LockScale>, %%<RndMeth>\nZC: %%<ZeroCross>, Ts = %%<SampleTime>')};
put(b, 'simulink/Sources/In1', 'x', 20, 300);
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'x_si', 100, 300, 'OutDataTypeStr', 'IntScal_u32', ...
    'ConvertRealWorld', 'Stored Integer (SI)', 'AttributesFormatString', dtc_fmt());
cst('x_min', '1', 100, 380);
put(b, 'simulink/Math Operations/MinMax', 'x_nz', 200, 320, 'Function', 'max', mm{:});
cst('h_zero', '0', 200, 460);
nl(b, 'x/1', 'x_si/1', 'x'); nl(b, 'x_si/1', 'x_nz/1', 'x_int'); nl(b, 'x_min/1', 'x_nz/2', 'x_min');
xs = 'x_nz'; hs = 'h_zero'; X = 300;
for s = [16 8 4 2]
    n = sprintf('s%d', s);
    put(b, 'simulink/Logic and Bit Operations/Shift Arithmetic', [n '_top'], X, 240, 'BitShiftNumberSource', 'Dialog', ...
        'BitShiftDirection', 'Right', 'BitShiftNumber', num2str(32 - s));
    put(b, 'simulink/Signal Attributes/Data Type Conversion', [n '_full'], X+80, 240, 'OutDataTypeStr', 'boolean', 'AttributesFormatString', dtc_fmt());
    put(b, 'simulink/Logic and Bit Operations/Bitwise Operator', [n '_low'], X, 320, 'logicop', 'AND', 'UseBitMask', 'on', ...
        'BitMask', num2str(2^(32 - s) - 1));
    put(b, 'simulink/Logic and Bit Operations/Shift Arithmetic', [n '_up'], X+80, 320, 'BitShiftNumberSource', 'Dialog', ...
        'BitShiftDirection', 'Left', 'BitShiftNumber', num2str(s));
    add_block('simulink/Signal Routing/Switch', [b '/' n '_xn'], 'Position', [X+160 290 X+200 350], 'Criteria', 'u2 ~= 0', ...
        'AttributesFormatString', sw_fmt());
    cst([n '_dh'], sprintf('H%d', s), X, 480);
    put(b, 'simulink/Math Operations/Sum', [n '_hadd'], X+80, 460, 'Inputs', '++', 'IconShape', 'rectangular', u32{:});
    add_block('simulink/Signal Routing/Switch', [b '/' n '_h'], 'Position', [X+160 430 X+200 490], 'Criteria', 'u2 ~= 0', ...
        'AttributesFormatString', sw_fmt());
    nl(b, [xs '/1'], [n '_top/1'], ''); nl(b, [n '_top/1'], [n '_full/1'], [n '_hi']); nl(b, [xs '/1'], [n '_low/1'], '');
    nl(b, [n '_low/1'], [n '_up/1'], [n '_lo']); nl(b, [xs '/1'], [n '_xn/1'], ''); nl(b, [n '_full/1'], [n '_xn/2'], [n '_isnorm']);
    nl(b, [n '_up/1'], [n '_xn/3'], [n '_shifted']); nl(b, [hs '/1'], [n '_h/1'], ''); nl(b, [n '_full/1'], [n '_h/2'], '');
    nl(b, [hs '/1'], [n '_hadd/1'], ''); nl(b, [n '_dh/1'], [n '_hadd/2'], [n '_dh']); nl(b, [n '_hadd/1'], [n '_h/3'], [n '_hinc']);
    xs = [n '_xn']; hs = [n '_h']; X = X + 260;
end
for s = {'x_nz', 'x1'; 'h_zero', 'h0'; 's16_xn', 'xn16'; 's8_xn', 'xn8'; 's4_xn', 'xn4'; 's16_h', 'h16'; 's8_h', 'h8'; 's4_h', 'h4'}'   % s2_h: named by the caller
    lh = get_param([b '/' s{1}], 'LineHandles'); set_param(lh.Outport(1), 'Name', s{2});
end
put(b, 'simulink/Logic and Bit Operations/Shift Arithmetic', 'xn_top', X, 240, 'BitShiftNumberSource', 'Dialog', ...
    'BitShiftDirection', 'Right', 'BitShiftNumber', 'SEG_SHIFT');
cst('seg_base', 'SEG_BASE', X, 180);
put(b, 'simulink/Math Operations/Sum', 'seg', X+80, 220, 'Inputs', '+-', 'IconShape', 'rectangular', u32{:});
cst('seg_one', '1', X+80, 160);
put(b, 'simulink/Math Operations/Sum', 'seg_next', X+160, 180, 'Inputs', '++', 'IconShape', 'rectangular', u32{:});
put(b, 'simulink/Logic and Bit Operations/Shift Arithmetic', 'xn_mid', X, 320, 'BitShiftNumberSource', 'Dialog', ...
    'BitShiftDirection', 'Right', 'BitShiftNumber', 'FRAC_SHIFT');
put(b, 'simulink/Logic and Bit Operations/Bitwise Operator', 'frac', X+80, 320, 'logicop', 'AND', 'UseBitMask', 'on', 'BitMask', '65535');
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'f_q16', X+160, 320, 'OutDataTypeStr', 'fixdt(0,16,16)', ...
    'ConvertRealWorld', 'Stored Integer (SI)', 'AttributesFormatString', dtc_fmt());
nl(b, 's2_xn/1', 'xn_top/1', 'xn'); nl(b, 'xn_top/1', 'seg/1', 'xn_hi'); nl(b, 'seg_base/1', 'seg/2', 'seg_base');
nl(b, 'seg/1', 'seg_next/1', 'seg_idx'); nl(b, 'seg_one/1', 'seg_next/2', 'seg_one');
nl(b, 's2_xn/1', 'xn_mid/1', ''); nl(b, 'xn_mid/1', 'frac/1', 'xn_mid_bits'); nl(b, 'frac/1', 'f_q16/1', 'f');
end

function lut2(b, tbl, sg, X)
% t0 = T[i], t1 = T[i+1] (Q16); v = t0 + round((t1 - t0) * f) for sg '+' (increasing table),
% v = t0 - round((t0 - t1) * f) for sg '-' (decreasing)
q = {'OutDataTypeStr', 'fixdt(0,16,16)', 'SaturateOnIntegerOverflow', 'off'};
for t = {'t0', 'seg', 120; 't1', 'seg_next', 180}'
    add_block('simulink/Lookup Tables/Direct Lookup Table (n-D)', [b '/' t{1}], 'Position', [X t{3}-15 X+60 t{3}+15], ...
        'NumberOfTableDimensions', '1', 'InputsSelectThisObjectFromTable', 'Element', 'TableIsInput', 'off', ...
        'Table', [tbl '*2^-16'], 'TableDataTypeStr', 'fixdt(0,16,16)', 'DiagnosticForOutOfRangeInput', 'None');
end
nl(b, 'seg/1', 't0/1', ''); nl(b, 'seg_next/1', 't1/1', 'i_next');
put(b, 'simulink/Math Operations/Sum', 'slope', X+100, 150, 'Inputs', '+-', 'IconShape', 'rectangular', q{:});
if sg == '+', nl(b, 't1/1', 'slope/1', 't1'); nl(b, 't0/1', 'slope/2', 't0');
else,         nl(b, 't0/1', 'slope/1', 't0'); nl(b, 't1/1', 'slope/2', 't1'); end
put(b, 'simulink/Math Operations/Product', 'inc', X+200, 200, 'RndMeth', 'Nearest', q{:});
put(b, 'simulink/Math Operations/Sum', 'v', X+300, 150, 'Inputs', ['+' sg], 'IconShape', 'rectangular', q{:});
nl(b, 'slope/1', 'inc/1', 'dt'); nl(b, 'f_q16/1', 'inc/2', 'f_q16'); nl(b, 't0/1', 'v/1', ''); nl(b, 'inc/1', 'v/2', 'v_inc');
end

function sqrt_lut(b)
% v (Q16 of sqrt(xn / 2^32)); y0 = (v + ((1 << h) >> 1)) >> h; correction:
% y = y0 + (x > y0^2 + y0) - (y0^2 - y0 >= x and y0 > 0); y = min(y, 65535)
u32 = {'OutDataTypeStr', 'IntScal_u32', 'SaturateOnIntegerOverflow', 'off'};
cst = @(nm, v, x, y) put(b, 'simulink/Sources/Constant', nm, x, y, 'Value', v, 'OutDataTypeStr', 'IntScal_u32', 'AttributesFormatString', const_fmt());
mm = {'OutDataTypeStr', 'IntScal_u32', 'Inputs', '2', 'AttributesFormatString', ...
    sprintf('%%<Function>, same DT: %%<InputSameDT>\nlock: %%<LockScale>, %%<RndMeth>\nZC: %%<ZeroCross>, Ts = %%<SampleTime>')};
bo = @(nm, x, y) put(b, 'simulink/Signal Attributes/Data Type Conversion', nm, x, y, 'OutDataTypeStr', 'boolean', 'AttributesFormatString', dtc_fmt());
normalise(b); X = 1700; lut2(b, 'T', '+', X);
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'v_si', X+400, 200, 'OutDataTypeStr', 'IntScal_u32', ...
    'ConvertRealWorld', 'Stored Integer (SI)', 'AttributesFormatString', dtc_fmt());
cst('rnd_one', '1', X+400, 280);
put(b, 'simulink/Logic and Bit Operations/Shift Arithmetic', 'pow_h', X+480, 280, 'BitShiftNumberSource', 'Input port', 'BitShiftDirection', 'Left');
put(b, 'simulink/Logic and Bit Operations/Shift Arithmetic', 'half_lsb', X+560, 280, 'BitShiftNumberSource', 'Dialog', ...
    'BitShiftDirection', 'Right', 'BitShiftNumber', '1');
put(b, 'simulink/Math Operations/Sum', 'v_rnd', X+640, 220, 'Inputs', '++', 'IconShape', 'rectangular', u32{:});
put(b, 'simulink/Logic and Bit Operations/Shift Arithmetic', 'y0', X+720, 220, 'BitShiftNumberSource', 'Input port', 'BitShiftDirection', 'Right');
nl(b, 'v/1', 'v_si/1', 'v'); nl(b, 'rnd_one/1', 'pow_h/1', 'rnd_one'); nl(b, 's2_h/1', 'pow_h/2', 'h'); nl(b, 'pow_h/1', 'half_lsb/1', 'pow_h');
nl(b, 'v_si/1', 'v_rnd/1', 'v_int'); nl(b, 'half_lsb/1', 'v_rnd/2', 'half_h'); nl(b, 'v_rnd/1', 'y0/1', 'v_rounding'); nl(b, 's2_h/1', 'y0/2', '');
X = X + 820;
put(b, 'simulink/Math Operations/Product', 'y_sq', X, 160, u32{:});
put(b, 'simulink/Math Operations/Sum', 'sq_up', X+80, 160, 'Inputs', '++', 'IconShape', 'rectangular', u32{:});
put(b, 'simulink/Math Operations/Sum', 'sq_dn', X+80, 240, 'Inputs', '+-', 'IconShape', 'rectangular', u32{:});
put(b, 'simulink/Math Operations/MinMax', 'hi_max', X+160, 160, 'Function', 'max', mm{:});
put(b, 'simulink/Math Operations/Sum', 'hi_d', X+240, 160, 'Inputs', '+-', 'IconShape', 'rectangular', u32{:});
bo('hi_b', X+320, 160);
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'hi_u', X+400, 160, 'OutDataTypeStr', 'IntScal_u32', 'AttributesFormatString', dtc_fmt());
put(b, 'simulink/Math Operations/MinMax', 'lo_min', X+160, 240, 'Function', 'min', mm{:});
put(b, 'simulink/Math Operations/Sum', 'lo_d', X+240, 240, 'Inputs', '+-', 'IconShape', 'rectangular', u32{:});
bo('lo_nz', X+320, 240); bo('y0_nz', X+320, 320);
add_block('simulink/Logic and Bit Operations/Logical Operator', [b '/not_lo'], 'Operator', 'NOT', 'AllPortsSameDT', 'on', 'Position', [X+400 225 X+430 255]);
add_block('simulink/Logic and Bit Operations/Logical Operator', [b '/lo_b'], 'Operator', 'AND', 'AllPortsSameDT', 'on', 'Position', [X+480 240 X+510 300]);
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'lo_u', X+560, 260, 'OutDataTypeStr', 'IntScal_u32', 'AttributesFormatString', dtc_fmt());
put(b, 'simulink/Math Operations/Sum', 'y_hi', X+480, 120, 'Inputs', '++', 'IconShape', 'rectangular', u32{:});
put(b, 'simulink/Math Operations/Sum', 'y_fix', X+640, 160, 'Inputs', '+-', 'IconShape', 'rectangular', u32{:});
cst('y_max', 'Y_MAX', X+640, 240);
put(b, 'simulink/Math Operations/MinMax', 'y_clamp', X+720, 180, 'Function', 'min', mm{:});
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'narrow', X+800, 180, 'OutDataTypeStr', 'IntScal_u16', 'AttributesFormatString', dtc_fmt());
put(b, 'simulink/Sinks/Out1', 'y', X+900, 180);
nl(b, 'y0/1', 'y_sq/1', 'y0'); nl(b, 'y0/1', 'y_sq/2', ''); nl(b, 'y_sq/1', 'sq_up/1', 'y0_sq'); nl(b, 'y0/1', 'sq_up/2', '');
nl(b, 'y_sq/1', 'sq_dn/1', ''); nl(b, 'y0/1', 'sq_dn/2', '');
nl(b, 'x_si/1', 'hi_max/1', ''); nl(b, 'sq_up/1', 'hi_max/2', 'y0_up'); nl(b, 'hi_max/1', 'hi_d/1', 'hi_m'); nl(b, 'sq_up/1', 'hi_d/2', '');
nl(b, 'hi_d/1', 'hi_b/1', 'hi_diff'); nl(b, 'hi_b/1', 'hi_u/1', 'is_hi');
nl(b, 'x_si/1', 'lo_min/1', ''); nl(b, 'sq_dn/1', 'lo_min/2', 'y0_dn'); nl(b, 'x_si/1', 'lo_d/1', ''); nl(b, 'lo_min/1', 'lo_d/2', 'lo_m');
nl(b, 'lo_d/1', 'lo_nz/1', 'lo_diff'); nl(b, 'lo_nz/1', 'not_lo/1', 'x_above'); nl(b, 'not_lo/1', 'lo_b/1', 'dn_ge_x');
nl(b, 'y0/1', 'y0_nz/1', ''); nl(b, 'y0_nz/1', 'lo_b/2', 'y0_pos'); nl(b, 'lo_b/1', 'lo_u/1', 'is_lo');
nl(b, 'y0/1', 'y_hi/1', ''); nl(b, 'hi_u/1', 'y_hi/2', 'hi_inc'); nl(b, 'y_hi/1', 'y_fix/1', 'y_up1'); nl(b, 'lo_u/1', 'y_fix/2', 'lo_dec');
nl(b, 'y_fix/1', 'y_clamp/1', 'y_fixed'); nl(b, 'y_max/1', 'y_clamp/2', 'y_max'); nl(b, 'y_clamp/1', 'narrow/1', 'y_u32'); nl(b, 'narrow/1', 'y/1', 'y');
note(b, 'x (unsigned, up to 32 bits, any scaling)', ['x1 = max(x, 1), xn = x1 << 2h in [2^30, 2^32) (4 stages); ' ...
    'i = (xn >> 24) - 64, f = (xn >> 8) AND 0xFFFF, v = T[i] + round((T[i+1] - T[i]) * f / 2^16); y0 = (v + 2^h / 2) >> h; ' ...
    'y = y0 + (x > y0^2 + y0) - (y0^2 - y0 >= x and y0 > 0), clamped to 65535.'], 'y (IntScal_u16) = round(sqrt(x))');
end

function rsqrt_lut(b, as_u32)
% as_u32: y = m << (h + ov) (Q31, = m << (16 - e)) instead of the outputs m, e
if nargin < 2, as_u32 = false; end
% v (Q16 of r - 1); m32 = 32768 + ((v + 1) >> 1); ov = m32 >> 16; m = ov ? 32768 : m32; e = 16 - h - ov;
% x = 0: m = 65535 (e is already 0)
u32 = {'OutDataTypeStr', 'IntScal_u32', 'SaturateOnIntegerOverflow', 'off'};
cst = @(nm, v, x, y) put(b, 'simulink/Sources/Constant', nm, x, y, 'Value', v, 'OutDataTypeStr', 'IntScal_u32', 'AttributesFormatString', const_fmt());
normalise(b); X = 1700; lut2(b, 'R', '-', X);
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'v_si', X+400, 200, 'OutDataTypeStr', 'IntScal_u32', ...
    'ConvertRealWorld', 'Stored Integer (SI)', 'AttributesFormatString', dtc_fmt());
cst('v_one', '1', X+400, 280);
put(b, 'simulink/Math Operations/Sum', 'v_rnd', X+480, 220, 'Inputs', '++', 'IconShape', 'rectangular', u32{:});
put(b, 'simulink/Logic and Bit Operations/Shift Arithmetic', 'v_q15', X+560, 220, 'BitShiftNumberSource', 'Dialog', ...
    'BitShiftDirection', 'Right', 'BitShiftNumber', '1');
cst('m_half', 'M_HALF', X+560, 300);
put(b, 'simulink/Math Operations/Sum', 'm_wide', X+640, 240, 'Inputs', '++', 'IconShape', 'rectangular', u32{:});
put(b, 'simulink/Logic and Bit Operations/Shift Arithmetic', 'm_hi', X+720, 320, 'BitShiftNumberSource', 'Dialog', ...
    'BitShiftDirection', 'Right', 'BitShiftNumber', '16');
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'm_ov', X+800, 320, 'OutDataTypeStr', 'boolean', 'AttributesFormatString', dtc_fmt());
add_block('simulink/Signal Routing/Switch', [b '/m_norm'], 'Position', [X+880 200 X+920 300], 'Criteria', 'u2 ~= 0', 'AttributesFormatString', sw_fmt());
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'x_nonzero', X+800, 420, 'OutDataTypeStr', 'boolean', 'AttributesFormatString', dtc_fmt());
cst('m_max', 'M_MAX', X+880, 360);
add_block('simulink/Signal Routing/Switch', [b '/m_sat'], 'Position', [X+980 260 X+1020 360], 'Criteria', 'u2 ~= 0', 'AttributesFormatString', sw_fmt());
nl(b, 'v/1', 'v_si/1', 'v'); nl(b, 'v_si/1', 'v_rnd/1', 'v_int'); nl(b, 'v_one/1', 'v_rnd/2', 'v_one'); nl(b, 'v_rnd/1', 'v_q15/1', 'v_rounding');
nl(b, 'v_q15/1', 'm_wide/1', 'm_frac'); nl(b, 'm_half/1', 'm_wide/2', 'm_half'); nl(b, 'm_wide/1', 'm_hi/1', 'm32');
nl(b, 'm_hi/1', 'm_ov/1', 'm_carry'); nl(b, 'm_half/1', 'm_norm/1', ''); nl(b, 'm_ov/1', 'm_norm/2', 'm_overflow'); nl(b, 'm_wide/1', 'm_norm/3', '');
nl(b, 'x_si/1', 'x_nonzero/1', ''); nl(b, 'm_norm/1', 'm_sat/1', 'm_normal'); nl(b, 'x_nonzero/1', 'm_sat/2', 'x_is_nonzero');
nl(b, 'm_max/1', 'm_sat/3', 'm_max');
nd = ['x1 = max(x, 1), xn = x1 << 2h in [2^30, 2^32) (4 stages); i = (xn >> 23) - 128, f = (xn >> 7) AND 0xFFFF, ' ...
    'v = R[i] - round((R[i] - R[i+1]) * f / 2^16) (Q16 of 1/sqrt(xn / 2^32) - 1); m = 32768 + ((v + 1) >> 1), ' ...
    'ov = m >> 16 (m = 65536 -> 32768); x = 0 -> m = 65535. '];
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'ov_u', X+880, 440, 'OutDataTypeStr', 'IntScal_u32', 'AttributesFormatString', dtc_fmt());
nl(b, 'm_ov/1', 'ov_u/1', '');
if as_u32
    put(b, 'simulink/Math Operations/Sum', 'y_shift', X+980, 480, 'Inputs', '++', 'IconShape', 'rectangular', u32{:});
    put(b, 'simulink/Logic and Bit Operations/Shift Arithmetic', 'y_q31', X+1080, 330, 'BitShiftNumberSource', 'Input port', 'BitShiftDirection', 'Left');
    put(b, 'simulink/Sinks/Out1', 'y', X+1180, 330);
    nl(b, 's2_h/1', 'y_shift/1', 'h'); nl(b, 'ov_u/1', 'y_shift/2', 'ov_inc'); nl(b, 'm_sat/1', 'y_q31/1', 'm_u32');
    nl(b, 'y_shift/1', 'y_q31/2', 'y_sh'); nl(b, 'y_q31/1', 'y/1', 'y');
    note(b, 'x (unsigned, up to 32 bits, any scaling)', [nd 'y = m << (h + ov) = m << (16 - e).'], ...
        'y (IntScal_u32, Q31): 1/sqrt(x) = y / 2^31');
    return;
end
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'm_u16', X+1080, 310, 'OutDataTypeStr', 'IntScal_u16', 'AttributesFormatString', dtc_fmt());
put(b, 'simulink/Sinks/Out1', 'm', X+1180, 310);
nl(b, 'm_sat/1', 'm_u16/1', 'm_u32'); nl(b, 'm_u16/1', 'm/1', 'm');
cst('e_base', 'E_BASE', X+640, 460);
put(b, 'simulink/Math Operations/Sum', 'e_shift', X+720, 480, 'Inputs', '+-', 'IconShape', 'rectangular', u32{:});
put(b, 'simulink/Math Operations/Sum', 'e_norm', X+980, 480, 'Inputs', '+-', 'IconShape', 'rectangular', u32{:});
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'e_u8', X+1080, 480, 'OutDataTypeStr', 'IntScal_u8', 'AttributesFormatString', dtc_fmt());
put(b, 'simulink/Sinks/Out1', 'e', X+1180, 480, 'Port', '2');
nl(b, 'e_base/1', 'e_shift/1', 'e_base'); nl(b, 's2_h/1', 'e_shift/2', 'h');
nl(b, 'e_shift/1', 'e_norm/1', 'e_raw'); nl(b, 'ov_u/1', 'e_norm/2', 'ov_dec'); nl(b, 'e_norm/1', 'e_u8/1', 'e_u32'); nl(b, 'e_u8/1', 'e/1', 'e');
note(b, 'x (unsigned, up to 32 bits, any scaling)', [nd 'e = 16 - h - ov.'], 'm (IntScal_u16), e (IntScal_u8): 1/sqrt(x) = m * 2^(-15 - e)');
end

function tan_block(b)
% |sin r|, |cos r| as SinCosLut; q odd: num = c, den = a, else num = a, den = c;
% t = (num * 1e4 + den / 2) / den, negative for odd q; den = 0: +max (q = 1) / -max (q = 3)
u32 = {'OutDataTypeStr', 'IntScal_u32', 'SaturateOnIntegerOverflow', 'off'};
cst = @(nm, v, t, x, y) put(b, 'simulink/Sources/Constant', nm, x, y, 'Value', v, 'OutDataTypeStr', t, 'AttributesFormatString', const_fmt());
bo = @(nm, x, y) put(b, 'simulink/Signal Attributes/Data Type Conversion', nm, x, y, 'OutDataTypeStr', 'boolean', 'AttributesFormatString', dtc_fmt());
sw = @(nm, x, y) add_block('simulink/Signal Routing/Switch', [b '/' nm], 'Position', [x y-30 x+50 y+30], 'Criteria', 'u2 ~= 0', 'AttributesFormatString', sw_fmt());
mm = {'OutDataTypeStr', 'IntScal_u32', 'Inputs', '2', 'AttributesFormatString', ...
    sprintf('%%<Function>, same DT: %%<InputSameDT>\nlock: %%<LockScale>, %%<RndMeth>\nZC: %%<ZeroCross>, Ts = %%<SampleTime>')};
d = sincos_front(b, 'lut');
X = 1100;
put(b, 'simulink/Logic and Bit Operations/Bitwise Operator', 'q_bit0', X, 40, 'logicop', 'AND', 'UseBitMask', 'on', 'BitMask', '1');
put(b, 'simulink/Logic and Bit Operations/Bitwise Operator', 'q_bit1', X, -40, 'logicop', 'AND', 'UseBitMask', 'on', 'BitMask', '2');
bo('q_odd', X+100, 40); bo('q_hi', X+100, -40);
for m = {'a_mag', 'a_si', 200; 'c_mag', 'c_si', 380}'
    put(b, 'simulink/Signal Attributes/Data Type Conversion', m{2}, X, m{3}, 'OutDataTypeStr', 'IntScal_u32', ...
        'ConvertRealWorld', 'Stored Integer (SI)', 'AttributesFormatString', dtc_fmt());
end
sw('sel_num', X+200, 200); sw('sel_den', X+200, 380);
nl(b, 'quadrant/1', 'q_bit0/1', 'q'); nl(b, 'quadrant/1', 'q_bit1/1', ''); nl(b, 'q_bit0/1', 'q_odd/1', 'q_b0'); nl(b, 'q_bit1/1', 'q_hi/1', 'q_b1');
nl(b, 'a_mag/1', 'a_si/1', 'a_q15'); nl(b, 'c_mag/1', 'c_si/1', 'c_q15');
nl(b, 'c_si/1', 'sel_num/1', 'c_int'); nl(b, 'q_odd/1', 'sel_num/2', 'q_is_odd'); nl(b, 'a_si/1', 'sel_num/3', 'a_int');
nl(b, 'a_si/1', 'sel_den/1', ''); nl(b, 'q_odd/1', 'sel_den/2', ''); nl(b, 'c_si/1', 'sel_den/3', '');
X = X + 300;
cst('tan_scale', 'TAN_SCALE', 'IntScal_u32', X, 140);
put(b, 'simulink/Math Operations/Product', 'num_scaled', X+100, 200, u32{:});
put(b, 'simulink/Logic and Bit Operations/Shift Arithmetic', 'den_half', X+100, 300, 'BitShiftNumberSource', 'Dialog', ...
    'BitShiftDirection', 'Right', 'BitShiftNumber', '1');
put(b, 'simulink/Math Operations/Sum', 'num_rnd', X+200, 240, 'Inputs', '++', 'IconShape', 'rectangular', u32{:});
cst('den_min', '1', 'IntScal_u32', X+100, 440);
put(b, 'simulink/Math Operations/MinMax', 'den_nz', X+200, 380, 'Function', 'max', mm{:});
put(b, 'simulink/Math Operations/Product', 'ratio', X+300, 300, 'Inputs', '*/', 'RndMeth', 'Floor', u32{:});
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'ratio_s32', X+400, 300, 'OutDataTypeStr', 'IntScal_s32', 'AttributesFormatString', dtc_fmt());
put(b, 'simulink/Math Operations/Unary Minus', 'ratio_neg', X+500, 360, 'SaturateOnIntegerOverflow', 'off');
sw('sel_sign', X+600, 300);
bo('den_ok', X+300, 460);
cst('tan_max', 'TAN_MAX', 'IntScal_s32', X+500, 520); cst('tan_min', 'TAN_MIN', 'IntScal_s32', X+500, 600);
sw('sel_sat', X+600, 560); sw('sel_out', X+700, 400);
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'y_dec', X+800, 400, 'OutDataTypeStr', 'NumScal0p0001_s32', ...
    'ConvertRealWorld', 'Stored Integer (SI)', 'AttributesFormatString', dtc_fmt());
put(b, 'simulink/Sinks/Out1', 'y_tan', X+900, 400);
nl(b, 'sel_num/1', 'num_scaled/1', 'num'); nl(b, 'tan_scale/1', 'num_scaled/2', 'tan_scale');
nl(b, 'sel_den/1', 'den_half/1', 'den'); nl(b, 'num_scaled/1', 'num_rnd/1', 'num_1e4'); nl(b, 'den_half/1', 'num_rnd/2', 'den_half');
nl(b, 'sel_den/1', 'den_nz/1', ''); nl(b, 'den_min/1', 'den_nz/2', 'den_min');
nl(b, 'num_rnd/1', 'ratio/1', 'num_rounding'); nl(b, 'den_nz/1', 'ratio/2', 'den_pos'); nl(b, 'ratio/1', 'ratio_s32/1', 'tan_mag');
nl(b, 'ratio_s32/1', 'ratio_neg/1', 'tan_pos'); nl(b, 'ratio_neg/1', 'sel_sign/1', 'tan_neg'); nl(b, 'q_odd/1', 'sel_sign/2', '');
nl(b, 'ratio_s32/1', 'sel_sign/3', ''); nl(b, 'sel_den/1', 'den_ok/1', '');
nl(b, 'tan_min/1', 'sel_sat/1', 'tan_min'); nl(b, 'q_hi/1', 'sel_sat/2', 'q_is_hi'); nl(b, 'tan_max/1', 'sel_sat/3', 'tan_max');
nl(b, 'sel_sign/1', 'sel_out/1', 'tan_signed'); nl(b, 'den_ok/1', 'sel_out/2', 'den_nonzero'); nl(b, 'sel_sat/1', 'sel_out/3', 'tan_sat');
nl(b, 'sel_out/1', 'y_dec/1', 'tan_s32'); nl(b, 'y_dec/1', 'y_tan/1', 'y_tan');
note(b, 'phi (IntScal_u16, 2^16 = one turn)', [d 'q = phi >> 14: num, den = (q odd ? c, a : a, c); ' ...
    't = (num * 1e4 + den / 2) / den, negative for odd q; den = 0: +max for q = 1, -max for q = 3.'], 'y_tan (NumScal0p0001_s32)');
end

function asin_block(b, is_acos)
% xc = clamp(x, -1, 1) (1e-4 stored), c3 = SqrtLut(9 * (1e8 - xc^2)), phi = Atan2Lut(3 * xc, c3) -> PhaseToAngle;
% acos = pi/2 - asin
mm = {'Inputs', '2', 'AttributesFormatString', ...
    sprintf('%%<Function>, same DT: %%<InputSameDT>\nlock: %%<LockScale>, %%<RndMeth>\nZC: %%<ZeroCross>, Ts = %%<SampleTime>')};
s32 = {'OutDataTypeStr', 'IntScal_s32', 'SaturateOnIntegerOverflow', 'off'};
u32 = {'OutDataTypeStr', 'IntScal_u32', 'SaturateOnIntegerOverflow', 'off'};
cst = @(nm, v, t, x, y) put(b, 'simulink/Sources/Constant', nm, x, y, 'Value', v, 'OutDataTypeStr', t, 'AttributesFormatString', const_fmt());
put(b, 'simulink/Sources/In1', 'x', 20, 200, 'OutDataTypeStr', 'NumScal0p0001_s16');
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'x_si', 100, 200, 'OutDataTypeStr', 'IntScal_s32', ...
    'ConvertRealWorld', 'Stored Integer (SI)', 'AttributesFormatString', dtc_fmt());
cst('x_one', 'X_ONE', 'IntScal_s32', 100, 280); cst('x_minus_one', 'X_MINUS_ONE', 'IntScal_s32', 200, 280);
put(b, 'simulink/Math Operations/MinMax', 'x_upper', 200, 200, 'Function', 'min', 'OutDataTypeStr', 'IntScal_s32', mm{:});
put(b, 'simulink/Math Operations/MinMax', 'x_clamp', 300, 220, 'Function', 'max', 'OutDataTypeStr', 'IntScal_s32', mm{:});
put(b, 'simulink/Math Operations/Abs', 'x_abs', 400, 300, s32{:});
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'ax', 480, 300, 'OutDataTypeStr', 'IntScal_u32', 'AttributesFormatString', dtc_fmt());
put(b, 'simulink/Math Operations/Product', 'x_sq', 560, 300, u32{:});
cst('one_sq', 'ONE_SQ', 'IntScal_u32', 560, 380);
put(b, 'simulink/Math Operations/Sum', 'c_sq', 660, 340, 'Inputs', '+-', 'IconShape', 'rectangular', u32{:});
cst('scale_sq', 'SCALE_SQ', 'IntScal_u32', 660, 420);
put(b, 'simulink/Math Operations/Product', 'c_sq9', 760, 360, u32{:});
add_block('lib_math/SqrtLut', [b '/root_c3'], 'Position', [860 340 940 400]);
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'den3', 1000, 370, 'OutDataTypeStr', 'IntScal_s16', 'AttributesFormatString', dtc_fmt());
cst('scale', 'SCALE', 'IntScal_s32', 400, 140);
put(b, 'simulink/Math Operations/Product', 'x3', 500, 180, s32{:});
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'num3', 1000, 180, 'OutDataTypeStr', 'IntScal_s16', 'AttributesFormatString', dtc_fmt());
add_block('lib_math/Atan2Lut', [b '/atan2_phase'], 'Position', [1100 180 1180 380]);
add_block('lib_math/PhaseToAngle', [b '/phase_rad'], 'Position', [1240 250 1320 310]);
put(b, 'simulink/Sinks/Out1', 'y_rad', 1560, 280);
nl(b, 'x/1', 'x_si/1', 'x'); nl(b, 'x_si/1', 'x_upper/1', 'x_s32'); nl(b, 'x_one/1', 'x_upper/2', 'x_one');
nl(b, 'x_upper/1', 'x_clamp/1', 'x_le_one'); nl(b, 'x_minus_one/1', 'x_clamp/2', 'x_minus_one');
nl(b, 'x_clamp/1', 'x_abs/1', 'xc'); nl(b, 'x_abs/1', 'ax/1', 'xc_mag'); nl(b, 'ax/1', 'x_sq/1', 'ax'); nl(b, 'ax/1', 'x_sq/2', '');
nl(b, 'one_sq/1', 'c_sq/1', 'one_sq'); nl(b, 'x_sq/1', 'c_sq/2', 'ax_sq'); nl(b, 'c_sq/1', 'c_sq9/1', 'c_sq');
nl(b, 'scale_sq/1', 'c_sq9/2', 'scale_sq'); nl(b, 'c_sq9/1', 'root_c3/1', 'c_sq_scaled'); nl(b, 'root_c3/1', 'den3/1', 'c3');
nl(b, 'x_clamp/1', 'x3/1', ''); nl(b, 'scale/1', 'x3/2', 'scale'); nl(b, 'x3/1', 'num3/1', 'x3_s32');
nl(b, 'num3/1', 'atan2_phase/1', 'y3'); nl(b, 'den3/1', 'atan2_phase/2', 'c3_s16'); nl(b, 'atan2_phase/1', 'phase_rad/1', 'phi');
if is_acos
    cst('half_pi', 'HALF_PI', 'AngScal0p0001_s16', 1240, 180);
    put(b, 'simulink/Math Operations/Sum', 'acos_rad', 1400, 260, 'Inputs', '+-', 'IconShape', 'rectangular', ...
        'OutDataTypeStr', 'AngScal0p0001_s16', 'SaturateOnIntegerOverflow', 'off');
    nl(b, 'half_pi/1', 'acos_rad/1', 'half_pi'); nl(b, 'phase_rad/1', 'acos_rad/2', 'asin_rad'); nl(b, 'acos_rad/1', 'y_rad/1', 'y_rad');
    d = 'acos = pi/2 - asin (15708 - asin, stored).';
else
    nl(b, 'phase_rad/1', 'y_rad/1', 'y_rad');
    d = '';
end
note(b, 'x (NumScal0p0001_s16)', ['xc = clamp(x, -1, 1); c3 = SqrtLut(9 * (1e8 - xc^2)) = 3 * sqrt(1 - xc^2) * 1e4; ' ...
    'asin = PhaseToAngle(Atan2Lut(3 * xc, c3)). ' d], 'y_rad (AngScal0p0001_s16)');
end

function mf_block(b, in, in_type, si_type, fname, code, outs, nin, nd, nout)
% Inport -> Data Type Conversion (stored integer) -> MATLAB Function (mask parameters NSTEPS, KQ
% [, LN_STEP, K_INT, K_FRAC] non-tunable) -> Data Type Conversion (stored integer) -> Outports
if isempty(in_type), put(b, 'simulink/Sources/In1', in, 20, 100);
else, put(b, 'simulink/Sources/In1', in, 20, 100, 'OutDataTypeStr', in_type); end
put(b, 'simulink/Signal Attributes/Data Type Conversion', [in '_si'], 120, 100, 'OutDataTypeStr', si_type, ...
    'ConvertRealWorld', 'Stored Integer (SI)', 'AttributesFormatString', dtc_fmt());
put(b, 'simulink/User-Defined Functions/MATLAB Function', fname, 260, 100);
ch = sfroot().find('-isa','Stateflow.EMChart','Path',[b '/' fname]);
ch.Script = code; ch.SaturateOnIntegerOverflow = false;
pt = {'NSTEPS', 'uint32'; 'KQ', 'uint32'; 'LN_STEP', 'int32'; 'K_INT', 'uint32'; 'K_FRAC', 'uint32'};
for k = 1:size(pt,1)
    dd = ch.find('-isa', 'Stateflow.Data', 'Name', pt{k,1});
    if ~isempty(dd), dd.Scope = 'Parameter'; dd.Tunable = false; dd.DataType = pt{k,2}; end
end
for k = 1:size(outs,1)
    ch.Outputs(k).DataType = outs{k,2};
    y = 100 + 60*(k-1);
    put(b, 'simulink/Signal Attributes/Data Type Conversion', [outs{k,1} '_out'], 420, y, 'OutDataTypeStr', outs{k,3}, ...
        'ConvertRealWorld', 'Stored Integer (SI)', 'AttributesFormatString', dtc_fmt());
    put(b, 'simulink/Sinks/Out1', outs{k,1}, 540, y);
    nl(b, sprintf('%s/%d', fname, k), [outs{k,1} '_out/1'], [outs{k,1} '_raw']); nl(b, [outs{k,1} '_out/1'], [outs{k,1} '/1'], outs{k,1});
end
nl(b, [in '/1'], [in '_si/1'], in); nl(b, [in '_si/1'], [fname '/1'], [in '_int']);
note(b, nin, nd, nout);
end

function s = sa_table()
A = round(log2(1 + 2.^-(1:20)) * 2^24);
s = {sprintf('A = uint32([%s ...', strjoin(string(A(1:7)), ' '))
     sprintf('    %s ...', strjoin(string(A(8:14)), ' '))
     sprintf('    %s]);   %% log2(1 + 2^-k), Q24, k = 1..20', strjoin(string(A(15:20)), ' '))};
end

function c = hdr(name, ov, proc, args, ret)
c = [{['function ' name]; '%#codegen'; ['% Overview        : ' ov]}; ...
    strcat({'% Processing      : '}, proc(1)); strcat({'%                   '}, proc(2:end)'); ...
    strcat({'% Arguments       : '}, args(1)); strcat({'%                   '}, args(2:end)'); ...
    {['% Return value    : ' ret]; '% Change history  : 2026-12-04 first version (lib_math)'}];
end

function c = log2_sub()
c = [{'function L = log2_q16(x, NSTEPS, KQ)'
'% log2(x) in Q16 (x = 0 -> 0): msb p, mantissa m Q30 in [1, 2); NSTEPS steps t = m + (m >> k)'
'% kept while t < 2 (s += log2(1 + 2^-k), Q24); residual log2(2 / m) ~ (2 - m) / (2 ln2) times KQ'}; sa_table(); {
'xn = x;'
'if xn == uint32(0)'
'    xn = uint32(1);'
'end'
'p = uint32(31);'
'if xn < uint32(65536)'
'    xn = xn * uint32(65536);   % << 16 (bitsll here: hisl_0019 false positive)'
'    p = p - uint32(16);'
'end'
'if xn < uint32(16777216)'
'    xn = xn * uint32(256);   % << 8'
'    p = p - uint32(8);'
'end'
'if xn < uint32(268435456)'
'    xn = xn * uint32(16);   % << 4'
'    p = p - uint32(4);'
'end'
'if xn < uint32(1073741824)'
'    xn = xn * uint32(4);   % << 2'
'    p = p - uint32(2);'
'end'
'if xn < uint32(2147483648)'
'    xn = xn * uint32(2);   % << 1'
'    p = p - uint32(1);'
'end'
'm = bitsra(xn, uint32(1));'
's = uint32(0);'
'for k = uint32(1):NSTEPS'
'    t = m + bitsra(m, k);'
'    if t < uint32(2147483648)'
'        m = t;'
'        s = s + A(k);'
'    end'
'end'
'd = uint32(2147483648) - m;'
'cr = bitsra(bitsra(d, uint32(7)) * KQ + uint32(32768), uint32(16));'
's = s + cr;'
'g = bitsra(uint32(16777344) - s, uint32(8));    % (2^24 + 2^7 - s) >> 8'
'L = bitsll(p, uint32(16)) + g;'
'end'}];
end

function s = log2_main()
c = [hdr('y = log2_core(x, NSTEPS, KQ)', 'y = round(log2(x) * 2^16), shift-add (no libm)', ...
    {'msb p (5 compare/shift stages), mantissa m in [1, 2) (Q30); NSTEPS steps', ...
     'm = m * (1 + 2^-k) while < 2, s = sum of log2(1 + 2^-k) (Q24 table);', ...
     'y = p * 2^16 + round((1 - s - residual) * 2^16), residual (2 - m) / (2 ln2) * KQ'}, ...
    {'x      - uint32 (x = 0 -> 0)', 'NSTEPS - 12 or 20 (parameter)', 'KQ     - 2^16 / ln2 or 0 (parameter)'}, 'y - uint32, Q16'); {
'y = log2_q16(x, NSTEPS, KQ);'
'end'
''}; log2_sub()];
s = strjoin(c, newline);
end

function s = ln_main()
c = [hdr('y = ln_core(x, NSTEPS, KQ, LN_STEP, K_INT, K_FRAC)', 'y = round(ln(x * step) * 1e4), from log2 (no libm)', ...
    {'L = log2(x) Q16 (shift-add); L = Lh * 2^16 + Ll; y = (Lh * K_INT + ((Ll * K_FRAC) >> 8)', ...
     '+ 1024) >> 11 (= L * ln2 * 1e4 / 2^16, Q11), + LN_STEP; x = 0 -> int32 minimum'}, ...
    {'x       - uint32', 'NSTEPS  - 12 or 20, KQ - residual factor (parameters)', 'LN_STEP - round(ln(step) * 1e4), int32 (parameter)', ...
     'K_INT   - ln2 * 1e4 * 2^11, K_FRAC - ln2 * 1e4 * 2^3 (parameters)'}, 'y - int32, 1e-4'); {
'L = log2_q16(x, NSTEPS, KQ);'
'lh = bitsra(L, uint32(16));'
'll = bitand(L, uint32(65535));'
'v = bitsra(lh * K_INT + bitsra(ll * K_FRAC, uint32(8)) + uint32(1024), uint32(11));'
'y = int32(v) + LN_STEP;'
'if x == uint32(0)'
'    y = int32(-2147483648);'
'end'
'end'
''}; log2_sub()];
s = strjoin(c, newline);
end

function s = exp_main(in, out)
% in: 'q16' (u int32, Q16 exponent of 2) or 'dec' (x int32, 1e-4, exponent of e);
% out: 'mant' ([m, e]: m * 2^(e - 15)) or 'u32' (Q16 for q16, 1e-4 for dec, clamped)
K = 65536 * log2(exp(1)) / 1e4; K0 = floor(K); C1 = floor((K - K0) * 65536);
KR = round(((K - K0) * 65536 - C1) * 65536);
if strcmp(in, 'q16'), a = 'u'; else, a = 'x'; end
if strcmp(out, 'mant'), o = '[m, e]'; else, o = 'y'; end
if strcmp(in, 'q16')
    nm = 'exp2_core'; ov = '2^u for u in Q16 (s32), shift-add (no libm)';
    pre = {'yq = a;'};
    p1 = 'u = I + F / 2^16; |u| -> yq';
    ain = 'u      - int32, Q16 exponent';
else
    nm = 'exp_core'; ov = 'e^x for x in 1e-4 (s32), via 2^(x * log2(e)), shift-add (no libm)';
    pre = {sprintf('if a > uint32(%d)                % |x| <= 44000', 440000000)
           sprintf('    a = uint32(%d);', 440000000)
           'end'
           'ah = bitsra(a, uint32(16));'
           'al = bitand(a, uint32(65535));'
           sprintf('yq = a * uint32(%d) + ah * uint32(%d) + bitsra(al * uint32(%d) + ah * uint32(%d) + bitsra(al * uint32(%d), uint32(16)) + uint32(32768), uint32(16));', K0, C1, C1, KR, KR)};
    p1 = sprintf('yq = |x| * log2(e) * 2^16 / 1e4 = %d |x| + (|x| * %d + ..) >> 16 (Q16)', K0, C1);
    ain = 'x      - int32, 1e-4';
end
if strcmp(out, 'mant')
    post = {'[m, e] = to_mant(mq, ex);'}; ret = 'm - uint16, Q15 (32768 .. 65535); e - int16: m * 2^(e - 15)';
    p3 = 'm = Q30 mantissa rounded to Q15 (65536 -> 32768, e + 1), e saturated to int16';
elseif strcmp(in, 'q16')
    post = {'y = to_u32(mq, ex - int32(14));'}; ret = 'y - uint32, Q16 of 2^u, clamped';
    p3 = 'y = round(mq * 2^(ex - 14)), clamped to 2^32 - 1';
else
    post = {'hi = bitsra(mq, uint32(16)) * uint32(625) + bitsra(bitand(mq, uint32(65535)) * uint32(625) + uint32(32768), uint32(16));'
            'y = to_u32(hi, ex - int32(10));'};
    ret = 'y - uint32, 1e-4 (e^x * 1e4), clamped';
    p3 = 'y = round(mq * 625 * 2^(ex - 26)) (1e4 / 2^16 = 625 / 2^12), clamped to 2^32 - 1';
end
c = [hdr(sprintf('%s = %s(%s, NSTEPS, KQ)', o, nm, a), ov, ...
    {['neg = input < 0, a = |input| (uint32, no overflow); ' p1], ...
     'mq, ex = 2^(+-yq / 2^16) = mq / 2^30 * 2^ex (shift-add, exp2_q30)', p3}, ...
    {ain, 'NSTEPS - 12 or 20 (parameter)', 'KQ     - ln2 * 2^16 or 0 (parameter)'}, ret); {
sprintf('neg = %s < int32(0);', a)
'a = uint32(0);'
'if neg'
sprintf('    a = uint32(-(%s + int32(1))) + uint32(1);', a)
'else'
sprintf('    a = uint32(%s);', a)
'end'}; pre; {
'[mq, ex] = exp2_q30(neg, yq, NSTEPS, KQ);'}; post; {'end'; ''}; exp2_sub()];
if strcmp(out, 'mant'), c = [c; {''}; mant_sub(strcmp(in, 'dec'))]; else, c = [c; {''}; u32_sub()]; end
s = strjoin(c, newline);
end

function c = exp2_sub()
c = [{'function [m, ex] = exp2_q30(neg, a, NSTEPS, KQ)'
'% 2^(+-a / 2^16) = m / 2^30 * 2^ex, m Q30 in [2^30, 2^31]: a = I * 2^16 + F; negative: 2^-(I + F / 2^16)'
'% = 2^(-I - 1) * 2^(1 - F / 2^16); r = F << 8 (Q24), m = 1: m += m >> k while r >= log2(1 + 2^-k);'
'% residual 2^r ~ 1 + r ln2: m += m * r * KQ (KQ = 0: no multiplication)'}; sa_table(); {
'ip = bitsra(a, uint32(16));'
'F = bitand(a, uint32(65535));'
'ex = int32(ip);'
'if neg'
'    ex = -ex;'
'    if F > uint32(0)'
'        F = uint32(65536) - F;'
'        ex = ex - int32(1);'
'    end'
'end'
'r = bitsll(F, uint32(8));'
'm = uint32(1073741824);'
'for k = uint32(1):NSTEPS'
'    ak = A(k);'
'    if r >= ak'
'        r = r - ak;'
'        m = m + bitsra(m, k);'
'    end'
'end'
'rq = bitsra(r * KQ, uint32(16));'
'm = m + bitsra(bitsra(m, uint32(14)) * rq, uint32(10));'
'end'}];
end

function c = mant_sub(lowsat)
c = {'function [mo, eo] = to_mant(m, ex)'
'% Q30 mantissa -> Q15 mo (32768 .. 65535) and exponent eo: value = mo * 2^(eo - 15), saturated'
'mm = bitsra(m + uint32(16384), uint32(15));'
'e32 = ex;'
'if mm > uint32(65535)'
'    mm = uint32(32768);'
'    e32 = e32 + int32(1);'
'end'
'mo = uint16(mm);'
'eo = int16(32767);'
'if e32 > int32(32767)'
'    mo = uint16(65535);'};
if lowsat
    c = [c; {
'elseif e32 < int32(-32768)'
'    mo = uint16(32768);'
'    eo = int16(-32768);'}];
end
c = [c; {
'else'
'    eo = int16(e32);'
'end'
'end'}];
end

function c = u32_sub()
c = {'function z = to_u32(w, sh)'
'% round(w * 2^sh), clamped to 0 .. 2^32 - 1 (w < 2^31)'
'z = uint32(4294967295);'
'if sh >= int32(0)'
'    s = uint32(sh);'
'    if s < uint32(32)'
'        if w <= bitsra(uint32(4294967295), s)'
'            z = bitsll(w, s);'
'        end'
'    end'
'else'
'    s = uint32(-sh);'
'    z = uint32(0);'
'    if s < uint32(32)'
'        z = bitsra(w + bitsll(uint32(1), s - uint32(1)), s);'
'    end'
'end'
'end'};
end

function s = sw_fmt()
% MAB db_0140: Switch parameters shown under the block
s = sprintf('%%<Criteria>, threshold %%<Threshold>\nsame DT: %%<InputSameDT>, lock: %%<LockScale>\n%%<RndMeth>, ZC: %%<ZeroCross>, Ts = %%<SampleTime>');
end

function s = dtc_fmt()
s = sprintf('%%<RndMeth>, %%<ConvertRealWorld>\nlock: %%<LockScale>, Ts = %%<SampleTime>');
end

function s = const_fmt()
s = sprintf('%%<OutDataTypeStr>, 1-D: %%<VectorParams1D>\n%%<SamplingMode>, lock: %%<LockScale>\nTs = %%<SampleTime>, frame %%<FramePeriod>');
end

function put(b, src, name, x, y, varargin)
h = 30; w = 50; if contains(src, {'In1','Out1'}), h = 14; w = 30; end
add_block(src, [b '/' name], 'Position', [x y - h/2 x + w y + h/2], varargin{:});
end

function nl(b, src, dst, name)
% lines from an Inport or a MATLAB Function show the propagated name; others get a label
% ('' = branch, no label)
h = add_line(b, src, dst, 'autorouting', 'on');
if isempty(name), return; end
sb = get_param(h,'SrcBlockHandle');
if strcmp(get_param(sb,'BlockType'), 'Inport') || (strcmp(get_param(sb,'BlockType'), 'SubSystem') && ...
        strcmp(get_param(sb,'SFBlockType'), 'MATLAB Function'))
    set_param(get_param(h,'SrcPortHandle'), 'ShowPropagatedSignals', 'on');
else
    set_param(h, 'Name', name);
end
end

function note(b, in, d, out)
% MAB jc_0603: tags in the order Input:/Description:/Output:
a = Simulink.Annotation([b '/description']); a.Text = sprintf('Input: %s\nDescription: %s\nOutput: %s', in, d, out);
a.HorizontalAlignment = 'left'; a.Position = [20 -160 560 -100];
end
