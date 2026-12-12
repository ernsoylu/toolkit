%BUILD_LIB_SIGNAL Build lib/lib_signal.slx (signal conditioning and control) and its "Signal"
% entry in lib.slx. Re-run after changing a block (deletes and recreates lib_signal).
%   Lookup1D, Lookup2D, LinearScale, PI,
%   LimitedIntegrator, SignalQualifier               : MATLAB Function core (int32 / uint32, element-wise)
%   LowPassPT1, RateLimiter, MovingAverage,
%   RangeCheck, GradientCheck                         : blocks only
% Blocks with a TaskRate run at it (input ports and states have SampleTime = TaskRate), like the
% timers: a block driven at another rate samples its input at TaskRate instead of silently
% scaling its time constants.
% Every block names its signal type(s) in the mask (T, Ty: dictionary alias such as
% NumScal0p01_s16, int8/uint8/int16/uint16 or fixdt(...); 8 or 16 bit, bias 0). The contents take
% the stored integer of the input in int32 (Data Type Conversion, Stored Integer), compute on stored
% integers and convert back. Parameters are real-world values; lib/signal_mask_init.m turns them into
% stored-integer constants (checked: representable, in range, no overflow) and sets the types of the
% contents (skipped in the locked library, so the masks are self-modifiable).

proj = currentProject; ld = fullfile(char(proj.RootFolder),'lib'); L = 'lib_signal';
if bdIsLoaded(L), close_system(L,0); end
f = fullfile(ld,[L '.slx']); if isfile(f), delete(f); end
new_system(L,'Library'); set_param(L,'EnableLBRepository','on');
T  = {'T','text','Data type of the input (e.g. NumScal0p01_s16)','IntScal_s16',[]};
Ty = {'Ty','text','Data type of the output','IntScal_s16',[]};
TR = {'TaskRate','edit','Task rate [s] (sample time of the block)','0.01',[]};
X = [40 230 420 610 800];                                      % grid columns (130 wide)

% ---- LowPassPT1: x(k) = x(k-1) + u - x(k-1)/N, y = x/N (N = Tau/TaskRate + 1, a = 1/N)
b = mk(L, 'LowPassPT1', [X(1) 40], ['First-order low-pass (PT1), y(k) = y(k-1) + (u - y(k-1))/N with N = round(Tau/TaskRate) + 1. ' ...
    'Kept without drift as x = N*y on stored integers: x(k) = x(k-1) + u - x(k-1)/N, y = x/N (int32 division, ' ...
    'rounded toward zero), so a constant u gives y = u exactly. Tau = 0: y = u. IC = initial y.'], ...
    [T; {'Tau','edit','Time constant Tau [s]','0.1',[]}; TR; {'IC','edit','Initial y','0',[]}], {'N','XIC'}, ...
    'disp(sprintf(''PT1\n\\tau = %g s'', Tau), ''texmode'', ''on'');');
put(b, 'simulink/Sources/In1', 'u', [20 93 50 107], 'SampleTime','TaskRate'); siconv(b, 'u_si', [90 85 150 115]);
udelay(b, 'x_prev', [90 160 130 190], 'XIC', 'TaskRate');
cst(b, 'n', [90 230 140 250], 'N');
prod_div(b, 'q_prev', [200 150 240 240]);
sum32(b, 'x_next', [300 70 330 210], '++-');
prod_div(b, 'y_si', [400 110 440 200]); outconv(b, [490 140 550 170]);
put(b, 'simulink/Sinks/Out1', 'y', [610 148 640 162]);
nl(b,'u/1','u_si/1','u'); nl(b,'u_si/1','x_next/1','u_si'); nl(b,'x_prev/1','x_next/2','x_prev');
nl(b,'x_prev/1','q_prev/1',''); nl(b,'n/1','q_prev/2','N'); nl(b,'q_prev/1','x_next/3','q_prev');
nl(b,'x_next/1','y_si/1','x'); nl(b,'n/1','y_si/2',''); nl(b,'y_si/1','y_type/1','y_si'); nl(b,'y_type/1','y/1','y');
nl(b,'x_next/1','x_prev/1','');
note(b, 'u (type T)', get_param(b,'Description'), 'y (type T)');

% ---- RateLimiter: y = y(k-1) + min(max(u - y(k-1), -Fall), Rise)
b = mk(L, 'RateLimiter', [X(2) 40], ['Slew-rate limiter / ramp: y(k) = y(k-1) + min(max(u - y(k-1), -Fall*TaskRate), ' ...
    'Rise*TaskRate). Rise, Fall in units of u per second (rounded to whole steps of T per task step, >= 1). ' ...
    'A setpoint ramp is a RateLimiter with Rise = Fall. IC = initial y.'], ...
    [T; {'Rise','edit','Rise rate [unit/s] (> 0)','100',[]}; {'Fall','edit','Fall rate [unit/s] (> 0)','100',[]}; TR; ...
     {'IC','edit','Initial y','0',[]}], {'RISE','FALL','ICSI'}, ...
    'plot([0.15 0.35 0.65 0.85],[0.25 0.25 0.75 0.75]); text(0.5,0.08,''rate limit'',''horizontalAlignment'',''center'');');
put(b, 'simulink/Sources/In1', 'u', [20 73 50 87], 'SampleTime','TaskRate'); siconv(b, 'u_si', [90 65 150 95]);
udelay(b, 'y_prev', [90 160 130 190], 'ICSI', 'TaskRate');
sum32(b, 'diff_u', [200 60 230 120], '+-');
cst(b, 'rise', [200 140 250 160], 'RISE'); mm(b, 'limit_rise', [290 70 320 130], 'min');
cst(b, 'fall', [290 150 350 170], '-FALL'); mm(b, 'limit_fall', [380 80 410 140], 'max');
sum32(b, 'y_next', [460 100 490 180], '++'); outconv(b, [540 125 600 155]);
put(b, 'simulink/Sinks/Out1', 'y', [660 133 690 147]);
nl(b,'u/1','u_si/1','u'); nl(b,'u_si/1','diff_u/1','u_si'); nl(b,'y_prev/1','diff_u/2','y_prev');
nl(b,'diff_u/1','limit_rise/1','du'); nl(b,'rise/1','limit_rise/2','RISE'); nl(b,'limit_rise/1','limit_fall/1','step_up');
nl(b,'fall/1','limit_fall/2','minus_FALL'); nl(b,'limit_fall/1','y_next/1','step_lim'); nl(b,'y_prev/1','y_next/2','');
nl(b,'y_next/1','y_type/1','y_si'); nl(b,'y_type/1','y/1','y'); nl(b,'y_next/1','y_prev/1','');
note(b, 'u (type T)', get_param(b,'Description'), 'y (type T)');

% ---- MovingAverage: S(k) = S(k-1) + u - u(k-N), y = S/N
b = mk(L, 'MovingAverage', [X(3) 40], ['Moving average of the last N samples: S(k) = S(k-1) + u(k) - u(k-N), ' ...
    'y = S/N (int32, rounded toward zero; exact running sum, no drift). N = 2 .. 1024 (any N). ' ...
    'IC = value of the samples before the first step.'], ...
    [T; {'N','edit','Number of samples N (2 .. 1024)','8',[]}; {'IC','edit','Initial samples','0',[]}], {'N','ICSI','SIC'}, ...
    'disp(sprintf(''mean\\nN = %d'', N));');
put(b, 'simulink/Sources/In1', 'u', [20 73 50 87]); siconv(b, 'u_si', [90 65 150 95]);
put(b, 'simulink/Discrete/Delay', 'u_old', [200 120 250 160], 'DelayLength','N', 'InitialCondition','ICSI', ...
    'SampleTime','-1', 'AttributesFormatString', sprintf('N = %%<DelayLength>, IC = %%<InitialCondition>'));
udelay(b, 'S_prev', [200 190 240 220], 'SIC');
% S_next inputs u, u_old, S_prev (feedback at the bottom: no crossing)
sum32(b, 'S_next', [300 60 330 220], '+-+'); cst(b, 'n', [300 240 350 260], 'N');
prod_div(b, 'avg', [400 120 440 210]); outconv(b, [490 150 550 180]);
put(b, 'simulink/Sinks/Out1', 'y', [610 158 640 172]);
nl(b,'u/1','u_si/1','u'); nl(b,'u_si/1','S_next/1','u_si'); nl(b,'u_si/1','u_old/1','');
nl(b,'u_old/1','S_next/2','u_old'); nl(b,'S_prev/1','S_next/3','S_prev');
nl(b,'S_next/1','avg/1','S'); nl(b,'n/1','avg/2','N'); nl(b,'avg/1','y_type/1','y_si'); nl(b,'y_type/1','y/1','y');
nl(b,'S_next/1','S_prev/1','');
note(b, 'u (type T)', get_param(b,'Description'), 'y (type T)');

% ---- Lookup1D (MATLAB Function: linear interpolation on stored integers)
b = mk(L, 'Lookup1D', [X(4) 40], ['1-D table with linear interpolation: y = TB(k) + (TB(k+1) - TB(k)) * (u - BP(k)) / ' ...
    '(BP(k+1) - BP(k)) for BP(k) <= u < BP(k+1), rounded to the nearest step of Ty (the magnitude of the ' ...
    'interpolated part rounded half up); y = TB(1) below BP(1), TB(end) above BP(end). BP in units of T ' ...
    '(strictly increasing), TB in units of Ty; both exact in their types. uint32 arithmetic, no 64-bit, no libm.'], ...
    [T; Ty; {'BP','edit','Breakpoints BP (units of T, increasing)','[0 100]',[]}; ...
     {'TB','edit','Table TB (units of Ty)','[0 100]',[]}], {'BPS','TBS'}, ...
    'plot([0.15 0.35 0.6 0.85],[0.25 0.6 0.7 0.3]); text(0.5,0.08,''lookup 1-D'',''horizontalAlignment'',''center'');');
put(b, 'simulink/Sources/In1', 'u', [20 93 50 107]); siconv(b, 'u_si', [90 85 150 115]);
core(b, 'lookup_core', [200 70 300 130], lookup_code(), {}, {'BPS','int32';'TBS','int32'});
outconv(b, [350 85 410 115]); put(b, 'simulink/Sinks/Out1', 'y', [470 93 500 107]);
nl(b,'u/1','u_si/1','u'); nl(b,'u_si/1','lookup_core/1','u_si'); nl(b,'lookup_core/1','y_type/1','');
nl(b,'y_type/1','y/1','y');
note(b, 'u (type T)', get_param(b,'Description'), 'y (type Ty)');

% ---- Lookup2D (MATLAB Function: bilinear interpolation on stored integers)
b = mk(L, 'Lookup2D', [X(3) 170], ['2-D table (map) with bilinear interpolation: Table(i, j) at (BP1(i), BP2(j)), ' ...
    'rows along u1, columns along u2; clamped outside both axes. Interpolated along u1 in the two neighbouring ' ...
    'columns, each rounded to a step of Ty, then along u2 (rounded): at most 1 step of Ty from the exact ' ...
    'bilinear value, exact on the grid lines. BP1 / BP2 in units of T1 / T2 (strictly increasing), Table in ' ...
    'units of Ty, all exact in their types. Element-wise for vectors (u1, u2 of the same width). uint32 / int32 arithmetic.'], ...
    [{'T1','text','Data type of u1','IntScal_s16',[]}; {'T2','text','Data type of u2','IntScal_s16',[]}; Ty; ...
     {'BP1','edit','Breakpoints BP1 of u1 (rows, increasing)','[0 100]',[]}; ...
     {'BP2','edit','Breakpoints BP2 of u2 (columns, increasing)','[0 100]',[]}; ...
     {'Table','edit','Table (numel(BP1) x numel(BP2), units of Ty)','[0 50; 50 100]',[]}], {'BP1S','BP2S','TBL'}, ...
    sprintf(['port_label(''input'',1,''u1''); port_label(''input'',2,''u2''); port_label(''output'',1,''y'');\n' ...
    'plot([0.25 0.45 0.75 0.55 0.25],[0.3 0.6 0.55 0.25 0.3]); text(0.5,0.08,''lookup 2-D'',''horizontalAlignment'',''center'');']));
put(b, 'simulink/Sources/In1', 'u1', [20 73 50 87]); siconv(b, 'u1_si', [90 65 150 95]);
put(b, 'simulink/Sources/In1', 'u2', [20 133 50 147], 'Port','2'); siconv(b, 'u2_si', [90 125 150 155]);
core(b, 'lookup2_core', [210 60 320 160], lookup2_code(), {}, {'BP1S','int32';'BP2S','int32';'TBL','int32'});
outconv(b, [370 95 430 125]); put(b, 'simulink/Sinks/Out1', 'y', [490 103 520 117]);
nl(b,'u1/1','u1_si/1','u1'); nl(b,'u2/1','u2_si/1','u2'); nl(b,'u1_si/1','lookup2_core/1','u1_si');
nl(b,'u2_si/1','lookup2_core/2','u2_si'); nl(b,'lookup2_core/1','y_type/1',''); nl(b,'y_type/1','y/1','y');
note(b, 'u1 (type T1), u2 (type T2)', get_param(b,'Description'), 'y (type Ty)');

% ---- LinearScale (MATLAB Function: y = (u - Offset) * Gain, correctly rounded)
b = mk(L, 'LinearScale', [X(5) 40], ['Linear scaling, e.g. ADC counts -> physical value: y = (u - Offset) * Gain, ' ...
    'rounded half away from zero to a step of Ty and saturated to the range of Ty. Offset in units of T, Gain in ' ...
    'units of Ty per unit of T. The gain in stored integers (Gain * step(T) / step(Ty)) is used as n/d ' ...
    '(n <= 8192, d <= 65535, relative error < 1e-4, else a mask error); uint32 arithmetic, no 64-bit.'], ...
    [T; Ty; {'Gain','edit','Gain (units of Ty per unit of T, ~= 0)','1',[]}; ...
     {'Offset','edit','Offset (units of T)','0',[]}], {'OFF','GN','GD','NEG','YLO','YHI'}, ...
    'disp(sprintf(''(u - %g)\\n* %g'', Offset, Gain));');
put(b, 'simulink/Sources/In1', 'u', [20 93 50 107]); siconv(b, 'u_si', [90 85 150 115]);
core(b, 'scale_core', [200 60 300 140], scale_code(), {}, ...
    {'OFF','int32';'GN','uint32';'GD','uint32';'NEG','boolean';'YLO','int32';'YHI','int32'});
outconv(b, [350 85 410 115]); put(b, 'simulink/Sinks/Out1', 'y', [470 93 500 107]);
nl(b,'u/1','u_si/1','u'); nl(b,'u_si/1','scale_core/1','u_si'); nl(b,'scale_core/1','y_type/1','');
nl(b,'y_type/1','y/1','y');
note(b, 'u (type T)', get_param(b,'Description'), 'y (type Ty)');

% ---- RangeCheck: fault = u < Lo OR u > Hi, y = fault ? Subst : u
b = mk(L, 'RangeCheck', [X(1) 170], ['Range (plausibility) check: fault = (u < Lo) OR (u > Hi); y = Subst while ' ...
    'fault, else u. Lo, Hi, Subst exact in T. Feed fault into a FaultCounter (lib_logic) to confirm it.'], ...
    [T; {'Lo','edit','Lower limit Lo','0',[]}; {'Hi','edit','Upper limit Hi','100',[]}; ...
     {'Subst','edit','Substitute value while out of range','0',[]}], {}, ...
    sprintf(['port_label(''input'',1,''u''); port_label(''output'',1,''y''); port_label(''output'',2,''fault'');\n' ...
    'disp(sprintf(''%%g .. %%g'', Lo, Hi));']));
put(b, 'simulink/Sources/In1', 'u', [20 83 50 97]);
% below: Lo > u (constant on top, u between the comparisons)
cmp(b, 'below', [120 40 180 70], '>', 'Lo', 'IntScal_s16', true);
cmp(b, 'above', [120 110 180 140], '>', 'Hi', 'IntScal_s16');
addop(b, 'out_of_range', [240 45 270 115], 'OR');
% subst above the fault line, select/2 level with the OR output: no crossing
put(b, 'simulink/Sources/Constant', 'subst', [240 -30 300 -10], 'Value','Subst', 'OutDataTypeStr','IntScal_s16');
put(b, 'simulink/Signal Routing/Switch', 'select', [360 0 410 160], 'Criteria','u2 ~= 0', 'AttributesFormatString', sw_fmt());
put(b, 'simulink/Sinks/Out1', 'y', [480 73 510 87]);
put(b, 'simulink/Sinks/Out1', 'fault', [480 253 510 267], 'Port','2');
nl(b,'u/1','below/2','u'); nl(b,'u/1','above/1',''); nl(b,'u/1','select/3','');
nl(b,'below/1','out_of_range/1','below'); nl(b,'above/1','out_of_range/2','above');
nl(b,'subst/1','select/1','subst'); nl(b,'out_of_range/1','select/2','fault'); nl(b,'out_of_range/1','fault/1','');
nl(b,'select/1','y/1','y');
note(b, 'u (type T)', get_param(b,'Description'), 'y (type T), fault (boolean)');

% ---- GradientCheck: fault = |u - u(k-1)| > MaxRate * TaskRate (not in the first step)
b = mk(L, 'GradientCheck', [X(2) 170], ['Gradient (jump) check: fault = |u - u(k-1)| > MaxRate*TaskRate (rounded to ' ...
    'steps of T), never in the first step. MaxRate in units of u per second, >= 0.'], ...
    [T; {'MaxRate','edit','Maximum rate [unit/s]','1000',[]}; TR], {'MAXD'}, ...
    'disp(sprintf(''|du/dt| > %g'', MaxRate));');
put(b, 'simulink/Sources/In1', 'u', [20 73 50 87], 'SampleTime','TaskRate'); siconv(b, 'u_si', [90 65 150 95]);
udelay(b, 'u_prev', [200 110 240 140], '0', 'TaskRate');
sum32(b, 'diff_u', [290 55 320 135], '+-');
put(b, 'simulink/Math Operations/Abs', 'abs_delta', [360 80 390 110], 'OutDataTypeStr','Inherit: Same as input', 'SaturateOnIntegerOverflow','on');
cmp(b, 'too_steep', [430 80 490 110], '>', 'MAXD', 'IntScal_s32');
put(b, 'simulink/Sources/Constant', 'one', [290 180 320 200], 'Value','true', 'OutDataTypeStr','boolean');
udelay(b, 'started', [360 175 400 205], '0', 'TaskRate');
addop(b, 'fault_and', [540 85 570 195], 'AND');
put(b, 'simulink/Sinks/Out1', 'fault', [630 133 660 147]);
nl(b,'u/1','u_si/1','u'); nl(b,'u_si/1','diff_u/1','u_si'); nl(b,'u_si/1','u_prev/1','');
nl(b,'u_prev/1','diff_u/2','u_prev'); nl(b,'diff_u/1','abs_delta/1','du'); nl(b,'abs_delta/1','too_steep/1','abs_delta');
nl(b,'one/1','started/1','one'); nl(b,'too_steep/1','fault_and/1','too_steep'); nl(b,'started/1','fault_and/2','started');
nl(b,'fault_and/1','fault/1','fault');
note(b, 'u (type T)', get_param(b,'Description'), 'fault (boolean)');

% ---- PI (MATLAB Function, integrator kept exact as A = sum of e * KIN, I = A / KID)
b = mk(L, 'PI', [X(1) 300], ['PI controller with anti-windup by conditional integration: y = sat(P + I, YMin, YMax), ' ...
    'P = Kp * e, I(k) = sat(I(k-1) + Ki * TaskRate * e, YMin, YMax), except I(k) = I(k-1) while P + I(k) is beyond ' ...
    'YMax with e > 0 or below YMin with e < 0 (no windup into the limit); R: I = 0. Gains in units of Ty per unit of T ' ...
    '(Ki per second). Exact integrator: A = sum of e * KIN on stored integers, I = A / KID rounded (no lost small ' ...
    'increments). Kp, Ki*TaskRate as n/d (mask error if not within 1e-4). int32 / uint32, no 64-bit.'], ...
    [T; Ty; {'Kp','edit','Proportional gain Kp','1',[]}; {'Ki','edit','Integral gain Ki [1/s]','1',[]}; TR; ...
     {'YMin','edit','Output minimum YMin','-100',[]}; {'YMax','edit','Output maximum YMax','100',[]}], ...
    {'KPN','KPD','KIN','KID','YMIN','YMAX','AMIN','AMAX'}, ...
    sprintf(['port_label(''input'',1,''e''); port_label(''input'',2,''R''); port_label(''output'',1,''y'');\n' ...
    'text(0.5,0.55,''\\fontsize{14}\\bfPI'',''horizontalAlignment'',''center'',''verticalAlignment'',''middle'',''texmode'',''on'');']));
put(b, 'simulink/Sources/In1', 'e', [20 63 50 77], 'SampleTime','TaskRate'); siconv(b, 'e_si', [90 55 150 85]);
put(b, 'simulink/Sources/In1', 'R', [20 123 50 137], 'OutDataTypeStr','boolean', 'Port','2', 'SampleTime','TaskRate');
udelay(b, 'A_prev', [120 180 160 210], '0', 'TaskRate');
core(b, 'pi_core', [220 50 340 210], pi_code(), {'y','int32';'A','int32'}, ...
    {'KPN','int32';'KPD','uint32';'KIN','int32';'KID','uint32';'YMIN','int32';'YMAX','int32';'AMIN','int32';'AMAX','int32'});
outconv(b, [400 75 460 105]); put(b, 'simulink/Sinks/Out1', 'y', [520 83 550 97]);
nl(b,'e/1','e_si/1','e'); nl(b,'e_si/1','pi_core/1','e_si'); nl(b,'R/1','pi_core/2','R');
nl(b,'A_prev/1','pi_core/3','A_prev'); nl(b,'pi_core/1','y_type/1',''); nl(b,'pi_core/2','A_prev/1','');
nl(b,'y_type/1','y/1','y');
note(b, 'e (type T), R (boolean)', get_param(b,'Description'), 'y (type Ty)');

% ---- LimitedIntegrator (MATLAB Function, same exact integrator)
b = mk(L, 'LimitedIntegrator', [X(2) 300], ['Integrator with limits and reset: y(k) = sat(y(k-1) + K * TaskRate * u, ' ...
    'Lo, Hi); R: y = IC. K in units of Ty per unit of T per second. Exact: A = sum of u * KN on stored integers, ' ...
    'y = A / KD rounded; K*TaskRate as n/d (mask error if not within 1e-4). int32 / uint32, no 64-bit.'], ...
    [T; Ty; {'K','edit','Gain K [1/s] (> 0)','1',[]}; TR; {'Lo','edit','Lower limit Lo','-100',[]}; ...
     {'Hi','edit','Upper limit Hi','100',[]}; {'IC','edit','Initial and reset value IC','0',[]}], ...
    {'KN','KD','AMIN','AMAX','AIC'}, ...
    sprintf(['port_label(''input'',1,''u''); port_label(''input'',2,''R''); port_label(''output'',1,''y'');\n' ...
    'disp(sprintf(''\\\\int u dt\\n[%%g, %%g]'', Lo, Hi), ''texmode'', ''on'');']));
put(b, 'simulink/Sources/In1', 'u', [20 63 50 77], 'SampleTime','TaskRate'); siconv(b, 'u_si', [90 55 150 85]);
put(b, 'simulink/Sources/In1', 'R', [20 123 50 137], 'OutDataTypeStr','boolean', 'Port','2', 'SampleTime','TaskRate');
udelay(b, 'A_prev', [120 180 160 210], 'AIC', 'TaskRate');
core(b, 'int_core', [220 50 340 210], int_code(), {'y','int32';'A','int32'}, ...
    {'KN','int32';'KD','uint32';'AMIN','int32';'AMAX','int32';'AIC','int32'});
outconv(b, [400 75 460 105]); put(b, 'simulink/Sinks/Out1', 'y', [520 83 550 97]);
nl(b,'u/1','u_si/1','u'); nl(b,'u_si/1','int_core/1','u_si'); nl(b,'R/1','int_core/2','R');
nl(b,'A_prev/1','int_core/3','A_prev'); nl(b,'int_core/1','y_type/1',''); nl(b,'int_core/2','A_prev/1','');
nl(b,'y_type/1','y/1','y');
note(b, 'u (type T), R (boolean)', get_param(b,'Description'), 'y (type Ty)');

% ---- SignalQualifier (MATLAB Function: freshness, last-valid hold, substitution, SigQual)
b = mk(L, 'SignalQualifier', [X(3) 300], ['Signal freshness and qualified-value selection. A step is good when fresh ' ...
    '(a new sample arrived, even with an unchanged value) AND ok (plausible, e.g. not RangeCheck fault). Good: age = 0, ' ...
    'y = u, q = VALID. Otherwise age counts task steps since the last good sample (saturates at 65535) and q = ' ...
    'NOT_AVAILABLE (y = Subst) before the first good sample, VALID (y = last good value) while age <= Timeout, ' ...
    'SUBSTITUTED (y = last good value held) while age <= Timeout + Hold, then INVALID (y = Subst). The next good ' ...
    'sample recovers to VALID at once. Timeout, Hold rounded up to whole task steps from their physical value.'], ...
    [T; {'Timeout','edit','Timeout [s]: max. age of a VALID value (> 0)','0.1',[]}; ...
     {'Hold','edit','Hold [s]: last good value held after the timeout (>= 0)','0.5',[]}; ...
     {'Subst','edit','Substitute value (startup, after the hold)','0',[]}; TR], {'TOT','TOH','SUBST'}, ...
    sprintf(['port_label(''input'',1,''u''); port_label(''input'',2,''fresh''); port_label(''input'',3,''ok'');\n' ...
    'port_label(''output'',1,''y''); port_label(''output'',2,''q''); port_label(''output'',3,''age'');']));
put(b, 'simulink/Sources/In1', 'u', [20 63 50 77], 'SampleTime','TaskRate'); siconv(b, 'u_si', [90 55 150 85]);
put(b, 'simulink/Sources/In1', 'fresh', [20 123 50 137], 'OutDataTypeStr','boolean', 'Port','2', 'SampleTime','TaskRate');
put(b, 'simulink/Sources/In1', 'ok', [20 163 50 177], 'OutDataTypeStr','boolean', 'Port','3', 'SampleTime','TaskRate');
udelay(b, 'held_prev', [120 220 160 250], '0', 'TaskRate');
udelay(b, 'seen_prev', [120 270 160 300], 'false', 'TaskRate');
udelay(b, 'age_prev', [120 320 160 350], '65535', 'TaskRate');
core(b, 'qual_core', [220 50 340 350], qual_code(), ...
    {'y','int32';'q','Enum: SigQual';'age','uint16';'held','int32';'seen','boolean'}, ...
    {'TOT','uint16';'TOH','uint16';'SUBST','int32'});
outconv(b, [400 65 460 95]); put(b, 'simulink/Sinks/Out1', 'y', [520 73 550 87]);
put(b, 'simulink/Sinks/Out1', 'q', [520 133 550 147], 'Port','2');
put(b, 'simulink/Sinks/Out1', 'age', [520 193 550 207], 'Port','3');
nl(b,'u/1','u_si/1','u'); nl(b,'u_si/1','qual_core/1','u_si'); nl(b,'fresh/1','qual_core/2','fresh');
nl(b,'ok/1','qual_core/3','ok'); nl(b,'held_prev/1','qual_core/4','held_prev'); nl(b,'seen_prev/1','qual_core/5','seen_prev');
nl(b,'age_prev/1','qual_core/6','age_prev'); nl(b,'qual_core/1','y_type/1',''); nl(b,'y_type/1','y/1','y');
nl(b,'qual_core/2','q/1',''); nl(b,'qual_core/3','age/1',''); nl(b,'qual_core/3','age_prev/1','');
nl(b,'qual_core/4','held_prev/1',''); nl(b,'qual_core/5','seen_prev/1','');
note(b, 'u (type T), fresh (boolean), ok (boolean)', get_param(b,'Description'), 'y (type T), q (SigQual), age (uint16, task steps)');

mab_attributes(L, strcat([L '/'], {'LowPassPT1','RateLimiter','MovingAverage','Lookup1D','Lookup2D','LinearScale','RangeCheck','GradientCheck','PI','LimitedIntegrator','SignalQualifier'}), [2.0 2.0], ...   % MAB layout (jc_0903) + block settings
    {'RangeCheck','u/1','select/3'; 'RangeCheck','u/1','above/1'; 'RangeCheck','out_of_range/1','fault/1'; 'RateLimiter','y_prev/1','y_next/2'});
set_param(L,'Lock','on'); save_system(L, f); addFile(proj, f);

% ---- "Signal" entry in lib.slx (opens lib_signal)
load_system('lib'); set_param('lib','Lock','off');
e = 'lib/Signal'; if getSimulinkBlockHandle(e) > 0, delete_block(e); end
add_block('built-in/Subsystem', e, 'Position',[960 60 1080 140], 'OpenFcn', L, ...
    'Description',['Opens lib_signal: LowPassPT1, RateLimiter, MovingAverage, Lookup1D, Lookup2D, LinearScale, RangeCheck, ' ...
    'GradientCheck, PI, LimitedIntegrator, SignalQualifier (8/16-bit integer / fixed point, int32 stored-integer math).']);
mk2 = Simulink.Mask.create(e); mk2.Display = 'disp(''Signal\nfilter, lookup\nchecks, PI'')';
set_param('lib','Lock','on'); save_system('lib');
fprintf('%s: 11 blocks\n', L);

% ======================================================================
function b = mk(L, name, xy, desc, prm, vars, disp_)
% masked subsystem; the init calls signal_mask_init and copies the constants the contents use
b = [L '/' name];
args = strjoin(cellfun(@(n) sprintf('''%s'', %s', n, n), prm(:,1)', 'uni', 0), ', ');
cp = strjoin(cellfun(@(n) sprintf('%s = c.%s;', n, n), vars, 'uni', 0), ' ');
init = sprintf('%% shared: lib/signal_mask_init.m (checks, stored-integer constants, types of the contents)\nc = signal_mask_init(gcb, ''%s'', struct(%s));\n%s', ...
    name, args, cp);
add_masked_block(b, [xy xy + [130 70]], desc, prm, init, disp_, 'on');
end

function put(b, src, name, pos, varargin)
add_block(src, [b '/' name], 'Position', pos, varargin{:});
end

function siconv(b, name, pos)
% input -> its stored integer as int32
put(b, 'simulink/Signal Attributes/Data Type Conversion', name, pos, 'OutDataTypeStr','IntScal_s32', ...
    'ConvertRealWorld','Stored Integer (SI)', 'SaturateOnIntegerOverflow','on');
end

function outconv(b, pos)
% int32 stored integer -> output type (set by the mask init); the value is in range by construction
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'y_type', pos, 'OutDataTypeStr','IntScal_s16', ...
    'ConvertRealWorld','Stored Integer (SI)', 'SaturateOnIntegerOverflow','on');
end

function sum32(b, name, pos, signs)
put(b, 'simulink/Math Operations/Sum', name, pos, 'Inputs',signs, 'IconShape','rectangular', ...
    'OutDataTypeStr','Inherit: Same as first input', 'AccumDataTypeStr','IntScal_s32', 'SaturateOnIntegerOverflow','on');
end

function prod_div(b, name, pos)
% int32 division rounded toward zero (C '/')
put(b, 'simulink/Math Operations/Product', name, pos, 'Inputs','*/', 'OutDataTypeStr','Inherit: Same as first input', ...
    'RndMeth','Simplest', 'SaturateOnIntegerOverflow','on');
end

function cst(b, name, pos, v)
put(b, 'simulink/Sources/Constant', name, pos, 'Value',v, 'OutDataTypeStr','IntScal_s32');
end

function mm(b, name, pos, fn)
put(b, 'simulink/Math Operations/MinMax', name, pos, 'Function',fn, 'Inputs','2');
end

function cmp(b, name, pos, op, c, t, cfirst)
% u <op> c: Relational Operator (logical output, inherited: jc_0651) with a Constant c of type t
% below-left on port 2; cfirst: c <op> u, the constant above-left on port 1 (u then goes to port 2)
put(b, 'simulink/Logic and Bit Operations/Relational Operator', name, pos, 'Operator',op, ...
    'OutDataTypeStr','Inherit: Logical (see Configuration Parameters: Optimization)');
if nargin > 6 && cfirst
    put(b, 'simulink/Sources/Constant', [name '_c'], [pos(1)-70 pos(2)-28 pos(1)-20 pos(2)-8], 'Value',c, 'OutDataTypeStr',t);
    add_line(b, [name '_c/1'], [name '/1'], 'autorouting','on');
else
    put(b, 'simulink/Sources/Constant', [name '_c'], [pos(1)-70 pos(4)+8 pos(1)-20 pos(4)+28], 'Value',c, 'OutDataTypeStr',t);
    add_line(b, [name '_c/1'], [name '/2'], 'autorouting','on');
end
end

function addop(b, name, pos, op)
put(b, 'simulink/Logic and Bit Operations/Logical Operator', name, pos, 'Operator',op);
end

function core(b, name, pos, code, outs, prms)
% MATLAB Function block: script, typed outputs, non-tunable parameters (mask variables)
put(b, 'simulink/User-Defined Functions/MATLAB Function', name, pos);
ch = sfroot().find('-isa','Stateflow.EMChart','Path',[b '/' name]);
ch.Script = code; ch.SaturateOnIntegerOverflow = false;
if isempty(outs), outs = {'y','int32'}; end
for k = 1:size(outs,1), dd = ch.find('-isa','Stateflow.Data','Name',outs{k,1}); dd.DataType = outs{k,2}; end
for k = 1:size(prms,1)
    dd = ch.find('-isa','Stateflow.Data','Name',prms{k,1});
    dd.Scope = 'Parameter'; dd.Tunable = false; dd.DataType = prms{k,2};
end
end

function udelay(b, name, pos, ic, ts)
if nargin < 5, ts = '-1'; end
put(b, 'simulink/Discrete/Unit Delay', name, pos, 'InitialCondition', ic, 'SampleTime', ts, ...
    'AttributesFormatString', sprintf('IC = %%<InitialCondition>\nTs = %%<SampleTime>'));
end

function s = sw_fmt()
% Switch parameters MAB db_0140 wants displayed (as lib/field_mask_init.m)
s = sprintf('%%<Criteria>, threshold %%<Threshold>\nsame DT: %%<InputSameDT>, lock: %%<LockScale>\n%%<RndMeth>, ZC: %%<ZeroCross>, Ts = %%<SampleTime>');
end

function nl(b, src, dst, name)
% MAB na_0009/jc_0009: lines from an Inport or a subsystem/chart output show the propagated
% name; lines from basic blocks get their own label
h = add_line(b, src, dst, 'autorouting','on');
if isempty(name), return; end                   % branch of an already named line
if any(strcmp(get_param(get_param(h,'SrcBlockHandle'),'BlockType'), {'Inport','SubSystem'}))
    set_param(get_param(h,'SrcPortHandle'),'ShowPropagatedSignals','on');
else
    set_param(h,'Name',name);
end
end

function note(b, in, desc, out)
% MAB jc_0603: description annotation, tags in the order Input:/Description:/Output:
w = @(tag, s) strjoin(textwrap({[tag ' ' s]}, 90), newline);
txt = strjoin({w('Input:',in), w('Description:',desc), w('Output:',out)}, newline);
a = Simulink.Annotation([b '/description']); a.Text = txt; a.HorizontalAlignment = 'left';
n = numel(strsplit(txt, newline)); a.Position = [20 -20-14*n 600 -20];
end

% ---- MATLAB Function code (MAB: header, results in variables, plain indices, integer loop counter).
% Every core works element-wise: vector inputs of any width (u1 / u2 of Lookup2D the same width; R
% scalar or as wide as the input).
function s = rdiv_code()
s = {
''
'function q = round_div(a, d)'
'% Overview        : a / d rounded half away from zero.'
'% Processing      : m = |a| (uint32), q = floor((m + floor(d/2)) / d), sign of a.'
'% Arguments       : a - dividend, int32, |a| <= 2^30'
'%                   d - divisor, uint32, 1 .. 65535'
'% Return value    : q - rounded quotient, int32'
'% Change history  : 2026-12-04 first version (lib_signal)'
'if a >= int32(0)'
'    m = uint32(a);'
'else'
'    m = uint32(-a);'
'end'
'h = bitsra(d, uint32(1));'
'r = idivide(m + h, d, ''floor'');'
'q = int32(r);'
'if a < int32(0)'
'    q = -q;'
'end'
'end'};
end

function s = interp_code()
% shared by Lookup1D and Lookup2D: segment search and rounded interpolation
s = {
''
'function [k, f, d] = segment(x, BPS)'
'% Overview        : segment of x in the breakpoints, clamped at both ends.'
'% Processing      : k = last i in 1 .. n-1 with BPS(i) <= x (linear search, k = 1 below'
'%                   BPS(1)); d = BPS(k+1) - BPS(k); f = x - BPS(k) limited to [0, d], so'
'%                   below the table f = 0 and above it f = d.'
'% Arguments       : x   - input, stored integer as int32'
'%                   BPS - breakpoints, stored integers, strictly increasing, int32'
'% Return value    : k   - segment index, uint32 (1 .. n-1)'
'%                   f   - position in the segment, uint32 (0 .. d)'
'%                   d   - segment width, uint32 (1 .. 65535)'
'% Change history  : 2026-12-04 first version (lib_signal)'
'nb = uint32(numel(BPS));'
'k = uint32(1);'
'for i = uint32(2):(nb - uint32(1))'
'    if x >= BPS(i)'
'        k = i;'
'    end'
'end'
'k1 = k + uint32(1);'
'x0 = BPS(k);'
'x1 = BPS(k1);'
'd = uint32(x1 - x0);'
'if x <= x0'
'    f = uint32(0);'
'elseif x >= x1'
'    f = d;'
'else'
'    f = uint32(x - x0);'
'end'
'end'
''
'function y = interp_one(y0, y1, f, d)'
'% Overview        : linear interpolation between y0 and y1 at f / d, rounded.'
'% Processing      : y = y0 +- floor((|y1 - y0| * f + floor(d/2)) / d) (magnitude rounded half'
'%                   up); |y1 - y0|, f, d <= 65535: the uint32 product and sum do not overflow.'
'% Arguments       : y0, y1 - end values, stored integers as int32 (16-bit range)'
'%                   f   - position, uint32 (0 .. d)'
'%                   d   - width, uint32 (1 .. 65535)'
'% Return value    : y   - interpolated value, int32 (y0 at f = 0, y1 at f = d)'
'% Change history  : 2026-12-04 first version (lib_signal)'
'h = bitsra(d, uint32(1));'
'if y1 >= y0'
'    dy = uint32(y1 - y0);'
'    q = idivide(dy * f + h, d, ''floor'');'
'    y = y0 + int32(q);'
'else'
'    dy = uint32(y0 - y1);'
'    q = idivide(dy * f + h, d, ''floor'');'
'    y = y0 - int32(q);'
'end'
'end'};
end

function s = lookup_code()
s = strjoin([{
'function y = lookup_core(x, BPS, TBS)'
'%#codegen'
'% Overview        : 1-D table lookup with linear interpolation on stored integers, element-wise.'
'% Processing      : per element: segment k, f, d of x (clamped, see segment), then'
'%                   y = interp_one(TBS(k), TBS(k+1), f, d).'
'% Arguments       : x   - input, stored integer(s) as int32'
'%                   BPS - breakpoints, stored integers, increasing (parameter, int32)'
'%                   TBS - table values, stored integers of the output (parameter, int32)'
'% Return value    : y   - output, stored integer(s) as int32, size of x'
'% Change history  : 2026-12-04 first version (lib_signal); element-wise'
'y = x;'
'nx = uint32(numel(x));'
'for e = uint32(1):nx'
'    xe = x(e);'
'    [k, f, d] = segment(xe, BPS);'
'    k1 = k + uint32(1);'
'    ye = interp_one(TBS(k), TBS(k1), f, d);'
'    y(e) = ye;'
'end'
'end'}; interp_code()], newline);
end

function s = lookup2_code()
s = strjoin([{
'function y = lookup2_core(x1, x2, BP1S, BP2S, TBL)'
'%#codegen'
'% Overview        : 2-D table lookup with bilinear interpolation on stored integers, element-wise.'
'% Processing      : per element: segments (k1, f1, d1) of x1 in BP1S and (k2, f2, d2) of x2 in'
'%                   BP2S (clamped); along x1 in the two neighbouring columns:'
'%                   r0 = interp_one(TBL(k1,k2), TBL(k1+1,k2)), r1 = interp_one(TBL(k1,k2+1),'
'%                   TBL(k1+1,k2+1)) (rounded), then y = interp_one(r0, r1, f2, d2).'
'% Arguments       : x1, x2 - inputs, stored integers as int32, same size'
'%                   BP1S, BP2S - breakpoints of x1 / x2 (parameters, int32)'
'%                   TBL - table, rows along BP1S, columns along BP2S (parameter, int32)'
'% Return value    : y   - output, stored integer(s) as int32, size of x1'
'% Change history  : 2026-12-04 first version (lib_signal)'
'y = x1;'
'nx = uint32(numel(x1));'
'for e = uint32(1):nx'
'    xa = x1(e);'
'    xb = x2(e);'
'    [k1, f1, d1] = segment(xa, BP1S);'
'    [k2, f2, d2] = segment(xb, BP2S);'
'    ka = k1 + uint32(1);'
'    kb = k2 + uint32(1);'
'    r0 = interp_one(TBL(k1, k2), TBL(ka, k2), f1, d1);'
'    r1 = interp_one(TBL(k1, kb), TBL(ka, kb), f1, d1);'
'    ye = interp_one(r0, r1, f2, d2);'
'    y(e) = ye;'
'end'
'end'}; interp_code()], newline);
end

function s = scale_code()
s = strjoin({
'function y = scale_core(x, OFF, GN, GD, NEG, YLO, YHI)'
'%#codegen'
'% Overview        : y = (x - OFF) * GN / GD, sign from NEG, rounded half away from zero,'
'%                   saturated; element-wise.'
'% Processing      : d = x - OFF (|d| <= 2^17), m = |d|, q = floor((m * GN + floor(GD/2)) / GD)'
'%                   (m * GN <= 2^30), negative when d and the gain have opposite signs, then'
'%                   limited to [YLO, YHI].'
'% Arguments       : x   - input, stored integer(s) as int32'
'%                   OFF - offset, stored integer of the input (parameter, int32)'
'%                   GN, GD - |gain| in stored integers = GN / GD (parameters, uint32)'
'%                   NEG - gain is negative (parameter, boolean)'
'%                   YLO, YHI - stored-integer range of the output (parameters, int32)'
'% Return value    : y   - output, stored integer(s) as int32, size of x'
'% Change history  : 2026-12-04 first version (lib_signal); element-wise'
'y = x;'
'h = bitsra(GD, uint32(1));'
'nx = uint32(numel(x));'
'for e = uint32(1):nx'
'    d = x(e) - OFF;'
'    pos = d >= int32(0);'
'    if pos'
'        m = uint32(d);'
'    else'
'        m = uint32(-d);'
'    end'
'    r = idivide(m * GN + h, GD, ''floor'');'
'    q = int32(r);'
'    if pos == NEG'
'        q = -q;'
'    end'
'    if q < YLO'
'        q = YLO;'
'    elseif q > YHI'
'        q = YHI;'
'    end'
'    y(e) = q;'
'end'
'end'}, newline);
end

function s = pi_code()
s = strjoin([{
'function [y, A] = pi_core(e, R, A_prev, KPN, KPD, KIN, KID, YMIN, YMAX, AMIN, AMAX)'
'%#codegen'
'% Overview        : PI controller, anti-windup by conditional integration (integrator'
'%                   holds while the output is beyond a limit and e pushes further into it);'
'%                   element-wise (R scalar or one per element).'
'% Processing      : P = round(e * KPN / KPD); A = A_prev + e * KIN limited to [AMIN, AMAX]'
'%                   (= [YMIN, YMAX] * KID), A = A_prev if P + round(A / KID) > YMAX with'
'%                   e > 0 or < YMIN with e < 0, A = 0 while R; I = round(A / KID);'
'%                   y = P + I limited to [YMIN, YMAX]. |e| <= 2^16, KPN <= 2^13, KIN <= 2^12,'
'%                   |A| <= 2^30: no int32 overflow.'
'% Arguments       : e   - control error, stored integer(s) as int32'
'%                   R   - reset of the integrator, boolean'
'%                   A_prev - integrator state of the previous step, int32, size of e'
'%                   KPN, KPD, KIN, KID - Kp and Ki*TaskRate in stored integers (parameters)'
'%                   YMIN, YMAX, AMIN, AMAX - output and integrator limits (parameters, int32)'
'% Return value    : y   - controller output, stored integer(s) as int32, size of e'
'%                   A   - integrator state, int32, size of e'
'% Change history  : 2026-12-04 first version (lib_signal); element-wise'
'%                   2026-12-11 anti-windup by conditional integration'
'y = e;'
'A = zeros(size(e), ''int32'');'
'ne = uint32(numel(e));'
'nr = uint32(numel(R));'
'for i = uint32(1):ne'
'    ir = i;'
'    if nr == uint32(1)'
'        ir = uint32(1);'
'    end'
'    ei = e(i);'
'    p = round_div(ei * KPN, KPD);'
'    if R(ir)'
'        a = int32(0);'
'    else'
'        a = A_prev(i) + ei * KIN;'
'        if a < AMIN'
'            a = AMIN;'
'        elseif a > AMAX'
'            a = AMAX;'
'        end'
'        q = round_div(a, KID);'
'        v = p + q;'
'        if (v > YMAX && ei > int32(0)) || (v < YMIN && ei < int32(0))'
'            a = A_prev(i);'
'        end'
'    end'
'    q = round_div(a, KID);'
'    v = p + q;'
'    if v < YMIN'
'        v = YMIN;'
'    elseif v > YMAX'
'        v = YMAX;'
'    end'
'    y(i) = v;'
'    A(i) = a;'
'end'
'end'}; rdiv_code()], newline);
end

function s = int_code()
s = strjoin([{
'function [y, A] = int_core(x, R, A_prev, KN, KD, AMIN, AMAX, AIC)'
'%#codegen'
'% Overview        : integrator with limits and reset, exact on stored integers; element-wise'
'%                   (R scalar or one per element).'
'% Processing      : A = AIC while R, else A = A_prev + x * KN limited to [AMIN, AMAX];'
'%                   y = round(A / KD). |x| <= 2^16, KN <= 2^12, |A| <= 2^30: no overflow.'
'% Arguments       : x   - input, stored integer(s) as int32'
'%                   R   - reset to IC, boolean'
'%                   A_prev - state of the previous step, int32, size of x'
'%                   KN, KD - K*TaskRate in stored integers = KN / KD (parameters)'
'%                   AMIN, AMAX, AIC - limits and reset value times KD (parameters, int32)'
'% Return value    : y   - output, stored integer(s) as int32, size of x'
'%                   A   - state, int32, size of x'
'% Change history  : 2026-12-04 first version (lib_signal); element-wise'
'y = x;'
'A = zeros(size(x), ''int32'');'
'nx = uint32(numel(x));'
'nr = uint32(numel(R));'
'for i = uint32(1):nx'
'    ir = i;'
'    if nr == uint32(1)'
'        ir = uint32(1);'
'    end'
'    if R(ir)'
'        a = AIC;'
'    else'
'        a = A_prev(i) + x(i) * KN;'
'        if a < AMIN'
'            a = AMIN;'
'        elseif a > AMAX'
'            a = AMAX;'
'        end'
'    end'
'    q = round_div(a, KD);'
'    y(i) = q;'
'    A(i) = a;'
'end'
'end'}; rdiv_code()], newline);
end

function s = qual_code()
s = strjoin({
'function [y, q, age, held, seen] = qual_core(u, fresh, ok, held_prev, seen_prev, age_prev, TOT, TOH, SUBST)'
'%#codegen'
'% Overview        : signal freshness and qualified-value selection, element-wise (fresh and ok'
'%                   scalar or one per element, both the same width).'
'% Processing      : good = fresh AND ok: age = 0, held = u, seen. Else age + 1 (saturates at'
'%                   65535), held and seen kept. Not seen: y = SUBST, NOT_AVAILABLE; age <= TOT:'
'%                   y = held, VALID; age <= TOH: y = held, SUBSTITUTED; else y = SUBST, INVALID.'
'% Arguments       : u   - input, stored integer(s) as int32'
'%                   fresh - a new sample arrived, boolean'
'%                   ok  - the sample is plausible, boolean'
'%                   held_prev, seen_prev, age_prev - states of the previous step, size of u'
'%                   TOT - timeout in task steps (parameter, uint16, >= 1)'
'%                   TOH - timeout + hold in task steps (parameter, uint16, <= 65534)'
'%                   SUBST - substitute value, stored integer (parameter, int32)'
'% Return value    : y   - output, stored integer(s) as int32, size of u'
'%                   q   - signal quality, SigQual, size of u'
'%                   age - task steps since the last good sample, uint16, size of u'
'%                   held, seen - states for the next step, size of u'
'% Change history  : 2026-12-06 first version (lib_signal)'
'y = u;'
'q = repmat(SigQual.NOT_AVAILABLE, size(u));'
'age = zeros(size(u), ''uint16'');'
'held = u;'
'seen = false(size(u));'
'nu = uint32(numel(u));'
'nf = uint32(numel(fresh));'
'for i = uint32(1):nu'
'    ir = i;'
'    if nf == uint32(1)'
'        ir = uint32(1);'
'    end'
'    good = fresh(ir) && ok(ir);'
'    if good'
'        a = uint16(0);'
'        hv = u(i);'
'        sv = true;'
'    else'
'        a = age_prev(i);'
'        if a < uint16(65535)'
'            a = a + uint16(1);'
'        end'
'        hv = held_prev(i);'
'        sv = seen_prev(i);'
'    end'
'    if ~sv'
'        v = SUBST;'
'        qv = SigQual.NOT_AVAILABLE;'
'    elseif a <= TOT'
'        v = hv;'
'        qv = SigQual.VALID;'
'    elseif a <= TOH'
'        v = hv;'
'        qv = SigQual.SUBSTITUTED;'
'    else'
'        v = SUBST;'
'        qv = SigQual.INVALID;'
'    end'
'    y(i) = v;'
'    q(i) = qv;'
'    age(i) = a;'
'    held(i) = hv;'
'    seen(i) = sv;'
'end'
'end'}, newline);
end
