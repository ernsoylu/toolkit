function ttl = field_mask_init(blk, kind, E, nEl, start, len, order, sgn, out)
%FIELD_MASK_INIT Shared mask initialization of the bit-field blocks (BitFieldExtract /
% BitFieldInsert in lib_bits, CanSignalUnpack / CanSignalPack in lib_can).
%   kind  'extract' | 'insert'
%   E     element width: word length (8/16/32) for a word, 8 for a CAN frame
%   nEl   number of elements: 1 for a word, frame bytes for CAN
%   start start bit (Intel: LSB; Motorola: MSB, DBC numbering), len 1..32
%   order 'Intel' | 'Motorola', sgn signed field, out output type ('auto' = smallest IntScal)
% Value bit v sits at frame bit f(v); element k holds bits k*E .. k*E+E-1. Per element the
% block masks the field bits (mb) and shifts them by sh (positive = right) into place, so
% no set bit is ever shifted out (overflow is an error in this configuration). Signed
% fields use integer subtraction only: no signed shifts, no bitwise ops on signed values,
% no stored-integer reinterpretation (all of which are MISRA / overflow issues).
sgn = isequal(sgn, 1) || isequal(sgn, true) || strcmp(sgn, 'on');
start = double(start); len = double(len); E = double(E); nEl = double(nEl);
if ~(isscalar(len) && len == round(len) && len >= 1 && len <= 32)
    error('lib_field:Length','%s: length must be an integer 1..32 (got %s).', blk, mat2str(len)); end
if ~(isscalar(start) && start == round(start) && start >= 0)
    error('lib_field:Start','%s: start bit must be an integer >= 0 (got %s).', blk, mat2str(start)); end
if ~(isscalar(nEl) && nEl == round(nEl) && nEl >= 1 && nEl <= 64)
    error('lib_field:Frame','%s: frame length must be an integer 1..64 bytes (got %s).', blk, mat2str(nEl)); end
if sgn && len < 2, error('lib_field:Length','%s: a signed field needs at least 2 bits.', blk); end
[idx, mb, vm, sh] = field_layout(E, nEl, start, len, order);
if nEl == 1, et = sprintf('IntScal_u%d', E); else, et = 'IntScal_u8'; end
if strcmpi(strtrim(out), 'auto') || isempty(strtrim(out))
    w = [8 16 32]; w = w(find(w >= len, 1)); out = sprintf('IntScal_%s%d', ifc(sgn,'s','u'), w);
end
if nEl == 1, where = sprintf('bits %d..%d', start, start + len - 1);
else, where = sprintf('%s %d|%d', order, start, len); end
ttl = sprintf('%s\n%s%s', where, ifc(sgn,'signed ',''), ifc(strcmp(kind,'extract'), ['-> ' out], 'insert'));

bd = bdroot(blk);
if strcmp(get_param(bd,'BlockDiagramType'),'library') && strcmp(get_param(bd,'Lock'),'on'), return; end
if isappdata(0,'field_mask_init_busy'), return; end      % adding blocks re-enters the init
% rebuild only when the contents differ: the signature is kept in the contents (the output
% port Description), which a library link resets on load, so a stale build is never kept
want = sprintf('%s|%s|%d|%d|%s|%s|%s|%s|%d', kind, et, nEl, sgn, out, mat2str(idx), mat2str(mb), mat2str(sh), len);
want = [want '|v5'];                                    % bump when the contents layout changes
op = find_system(blk,'LookUnderMasks','all','FollowLinks','on','SearchDepth',1,'BlockType','Outport');
if numel(op) == 1 && strcmp(get_param(op{1},'Description'), want), return; end
setappdata(0,'field_mask_init_busy',true); c = onCleanup(@() rmappdata(0,'field_mask_init_busy'));
build(blk, kind, nEl, et, sgn, out, idx, mb, vm, sh, len, E, want, where);
end

% ======================================================================
function build(blk, kind, nEl, et, sgn, out, idx, mb, vm, sh, len, E, want, where)
f = {'LookUnderMasks','all','FollowLinks','on','SearchDepth',1};
delete_line(find_system(blk, f{:}, 'FindAll','on','Type','line'));
c = find_system(blk, f{:}, 'Type','Block'); delete_block(c(2:end));
a = find_system(blk, f{:}, 'FindAll','on','Type','annotation');
for k = 1:numel(a), delete(get_param(a(k),'Object')); end
n = numel(idx); y = 100; dx = 120; L = 'simulink/Logic and Bit Operations/'; A = 'simulink/Signal Attributes/';
din = ifc(nEl == 1, 'u', 'frame'); zb = {'IndexMode','Zero-based','IndexOptionArray',{'Index vector (dialog)'}};
if strcmp(kind, 'extract')
    vout = ifc(nEl == 1, 'y', 'value');
    put(blk, 'simulink/Sources/In1', din, 20, y, 'OutDataTypeStr', et, 'PortDimensions', num2str(nEl));
    put(blk, 'simulink/Signal Routing/Selector', 'select', dx, y, zb{:}, 'IndexParamArray', {mat2str(idx)}, 'InputPortWidth', num2str(nEl));
    put(blk, [A 'Data Type Conversion'], 'widen', 2*dx, y, 'OutDataTypeStr', 'IntScal_u32');
    put(blk, [L 'Bitwise Operator'], 'field_bits', 3*dx, y, 'logicop','AND','UseBitMask','on','BitMask', mat2str(mb));
    put(blk, [L 'Shift Arithmetic'], 'shift_parts', 4*dx, y, 'BitShiftNumberSource','Dialog', ...
        'BitShiftDirection','Bidirectional','BitShiftNumber', mat2str(sh));
    nl(blk, [din '/1'], 'select/1', din); nl(blk, 'select/1', 'widen/1', 'parts');
    nl(blk, 'widen/1', 'field_bits/1', 'parts_wide'); nl(blk, 'field_bits/1', 'shift_parts/1', 'parts_masked');
    if n > 1
        put(blk, [L 'Bitwise Operator'], 'or_parts', 5*dx, y, 'logicop','OR','UseBitMask','off','NumInputPorts','1');
        nl(blk, 'shift_parts/1', 'or_parts/1', 'parts_aligned'); src = 'or_parts/1';
    else
        src = 'shift_parts/1';
    end
    x = 6*dx;
    if sgn          % y = sign ? -(s32)(~v & m1) - 1 : (s32)(v & m1),  m1 = 2^(len-1) - 1
        m1 = num2str(2^(len-1) - 1); yn = y - 100; yp = y + 100;
        put(blk, [L 'Bitwise Operator'], 'not_field', x, yn, 'logicop','NOT');
        put(blk, [L 'Bitwise Operator'], 'inv_low', x + dx, yn, 'logicop','AND','UseBitMask','on','BitMask', m1);
        put(blk, [A 'Data Type Conversion'], 'inv_s32', x + 2*dx, yn, 'OutDataTypeStr', 'int32');
        put(blk, 'simulink/Math Operations/Unary Minus', 'negate', x + 3*dx, yn, 'SaturateOnIntegerOverflow','off');
        put(blk, 'simulink/Math Operations/Bias', 'minus_one', x + 4*dx, yn, 'Bias', '-1', 'SaturateOnIntegerOverflow','off');
        put(blk, [L 'Bitwise Operator'], 'sign_bit', x, y, 'logicop','AND','UseBitMask','on','BitMask', num2str(2^(len-1)));
        put(blk, [A 'Data Type Conversion'], 'is_neg', x + dx, y, 'OutDataTypeStr', 'boolean');   % x != 0
        put(blk, [L 'Bitwise Operator'], 'low_bits', x, yp, 'logicop','AND','UseBitMask','on','BitMask', m1);
        put(blk, [A 'Data Type Conversion'], 'pos', x + dx, yp, 'OutDataTypeStr', 'int32');
        tall(blk, 'sign_ext', x + 5*dx, yn, 100, 'Criteria','u2 ~= 0');
        nl(blk, src, 'sign_bit/1', 'field'); nl(blk, src, 'low_bits/1', ''); nl(blk, src, 'not_field/1', '');
        nl(blk, 'sign_bit/1', 'is_neg/1', 'field_msb'); nl(blk, 'is_neg/1', 'sign_ext/2', 'negative');
        nl(blk, 'low_bits/1', 'pos/1', 'magnitude'); nl(blk, 'pos/1', 'sign_ext/3', 'value_pos');
        nl(blk, 'not_field/1', 'inv_low/1', 'field_inv'); nl(blk, 'inv_low/1', 'inv_s32/1', 'magnitude_inv');
        nl(blk, 'inv_s32/1', 'negate/1', 'magnitude_s32'); nl(blk, 'negate/1', 'minus_one/1', 'negated');
        nl(blk, 'minus_one/1', 'sign_ext/1', 'value_neg');
        src = 'sign_ext/1'; x = x + 6*dx;
    end
    put(blk, [A 'Data Type Conversion'], 'to_out', x, y, 'OutDataTypeStr', out, 'ConvertRealWorld', 'Stored Integer (SI)');
    put(blk, 'simulink/Sinks/Out1', vout, x + dx, y);
    nl(blk, src, 'to_out/1', ifc(sgn, 'value_s32', 'field')); nl(blk, 'to_out/1', [vout '/1'], vout);
    op = [blk '/' vout];
    io = {sprintf('%s (%s%s)', din, et, ifc(nEl > 1, sprintf(' [%d]', nEl), '')), sprintf('%s (%s)', vout, out)};
    d = sprintf(['Reads %s (%d bits%s): per element, field bits AND [%s], shift %s (positive = right), ' ...
        'OR. Stored-integer conversion to the output type.'], where, len, ifc(sgn, ', two''s complement', ''), ...
        strjoin(arrayfun(@(m) sprintf('0x%X', m), mb, 'UniformOutput', false), ' '), mat2str(sh));
else
    vin = 'value'; dout = ifc(nEl == 1, 'y', 'frame_out');
    put(blk, 'simulink/Sources/In1', din, 20, y - 80, 'OutDataTypeStr', et, 'PortDimensions', num2str(nEl));
    put(blk, 'simulink/Sources/In1', vin, 20, y + 80);
    x = dx;
    if sgn          % raw = v >= 0 ? (u32)v : ~(u32)(-(v + 1))  (two's complement bits, no reinterpretation)
        % rows: rp positive path, rc sign, rn negative path; twos: rn mag_u32, rt control, rq inverted
        rp = y + 80; rc = y + 160; rn = y + 240; rt = y + 380; rq = y + 520;
        put(blk, [A 'Data Type Conversion'], 'v_s32', x, rp, 'OutDataTypeStr', 'int32', 'ConvertRealWorld', 'Stored Integer (SI)');
        put(blk, 'simulink/Math Operations/Sign', 'v_sign', x + dx, rc, 'AttributesFormatString', 'ZC: %<ZeroCross>, Ts = %<SampleTime>');
        put(blk, 'simulink/Math Operations/Bias', 'sign_plus_one', x + 2*dx, rc, 'Bias', '1', 'SaturateOnIntegerOverflow','off');
        put(blk, [A 'Data Type Conversion'], 'not_neg', x + 3*dx, rc, 'OutDataTypeStr', 'boolean');   % sign + 1 != 0
        put(blk, 'simulink/Math Operations/Bias', 'plus_one', x + dx, rn, 'Bias', '1', 'SaturateOnIntegerOverflow','off');
        put(blk, 'simulink/Math Operations/Unary Minus', 'negate', x + 2*dx, rn, 'SaturateOnIntegerOverflow','off');
        tall(blk, 'magnitude', x + 4*dx, rp, 80, 'Criteria','u2 ~= 0');
        put(blk, [A 'Data Type Conversion'], 'mag_u32', x + 5*dx, rn, 'OutDataTypeStr', 'IntScal_u32');
        put(blk, [L 'Bitwise Operator'], 'not_mag', x + 6*dx, rq, 'logicop','NOT');
        tall(blk, 'twos', x + 7*dx, rn, 140, 'Criteria','u2 ~= 0');
        nl(blk, [vin '/1'], 'v_s32/1', vin); nl(blk, 'v_s32/1', 'v_sign/1', 'value_s32');
        nl(blk, 'v_s32/1', 'magnitude/1', ''); nl(blk, 'v_s32/1', 'plus_one/1', '');
        nl(blk, 'v_sign/1', 'sign_plus_one/1', 'value_sign'); nl(blk, 'sign_plus_one/1', 'not_neg/1', 'sign_shifted');
        nl(blk, 'not_neg/1', 'magnitude/2', 'non_negative'); nl(blk, 'not_neg/1', 'twos/2', '');
        nl(blk, 'plus_one/1', 'negate/1', 'value_plus_one'); nl(blk, 'negate/1', 'magnitude/3', 'value_neg');
        nl(blk, 'magnitude/1', 'mag_u32/1', 'magnitude'); nl(blk, 'mag_u32/1', 'twos/1', 'magnitude_u32');
        nl(blk, 'mag_u32/1', 'not_mag/1', ''); nl(blk, 'not_mag/1', 'twos/3', 'magnitude_inv');
        src = 'twos/1'; x = x + 8*dx; ry = rt;
    else
        put(blk, [A 'Data Type Conversion'], 'raw', x, y + 80, 'OutDataTypeStr', 'IntScal_u32', 'ConvertRealWorld', 'Stored Integer (SI)');
        nl(blk, [vin '/1'], 'raw/1', vin); src = 'raw/1'; x = x + dx; ry = y + 80;
    end
    put(blk, 'simulink/Signal Routing/Selector', 'repeat', x, ry, zb{:}, 'IndexParamArray', {mat2str(zeros(1, n))}, 'InputPortWidth', '1');
    put(blk, [L 'Bitwise Operator'], 'field_bits', x + dx, ry, 'logicop','AND','UseBitMask','on','BitMask', mat2str(vm));
    put(blk, [L 'Shift Arithmetic'], 'place_parts', x + 2*dx, ry, 'BitShiftNumberSource','Dialog', ...
        'BitShiftDirection','Bidirectional','BitShiftNumber', mat2str(-sh));
    put(blk, [A 'Data Type Conversion'], 'narrow', x + 3*dx, ry, 'OutDataTypeStr', et);
    put(blk, 'simulink/Signal Routing/Selector', 'select', x, y - 80, zb{:}, 'IndexParamArray', {mat2str(idx)}, 'InputPortWidth', num2str(nEl));
    put(blk, [L 'Bitwise Operator'], 'keep', x + dx, y - 80, 'logicop','AND','UseBitMask','on','BitMask', mat2str(2^E - 1 - mb));
    put(blk, [L 'Bitwise Operator'], 'merge', x + 4*dx, y, 'logicop','OR','UseBitMask','off','NumInputPorts','2');
    put(blk, 'simulink/Math Operations/Assignment', 'write_parts', x + 5*dx, y - 40, zb{:}, ...
        'IndexParamArray', {mat2str(idx)}, 'NumberOfDimensions', '1');
    put(blk, 'simulink/Sinks/Out1', dout, x + 6*dx, y - 40);
    nl(blk, src, 'repeat/1', 'raw'); nl(blk, 'repeat/1', 'field_bits/1', 'raw_parts');
    nl(blk, 'field_bits/1', 'place_parts/1', 'value_parts'); nl(blk, 'place_parts/1', 'narrow/1', 'parts_placed');
    nl(blk, 'narrow/1', 'merge/2', 'parts_new');
    nl(blk, [din '/1'], 'select/1', din); nl(blk, [din '/1'], 'write_parts/1', '');
    nl(blk, 'select/1', 'keep/1', 'parts_old'); nl(blk, 'keep/1', 'merge/1', 'parts_kept');
    nl(blk, 'merge/1', 'write_parts/2', 'parts'); nl(blk, 'write_parts/1', [dout '/1'], dout);
    op = [blk '/' dout];
    io = {sprintf('%s (%s%s), %s', din, et, ifc(nEl > 1, sprintf(' [%d]', nEl), ''), vin), sprintf('%s (%s)', dout, et)};
    d = sprintf(['Writes %s (%d bits%s) into %s, other bits unchanged: value bits AND [%s], shift %s (positive = right), ' ...
        'merged into the selected elements (old AND NOT field).'], where, len, ifc(sgn, ', two''s complement', ''), din, ...
        strjoin(arrayfun(@(m) sprintf('0x%X', m), vm, 'UniformOutput', false), ' '), mat2str(-sh));
end
set_param(op, 'Description', want);
an = Simulink.Annotation([blk '/description']);
an.Text = sprintf('Input: %s\nDescription: %s\nOutput: %s', io{1}, d, io{2});
an.HorizontalAlignment = 'left'; an.Position = [20 -60 900 -10];
% MAB db_0140: show the non-default parameters
dtc = find_system(blk, f{:}, 'BlockType','DataTypeConversion');
for k = 1:numel(dtc)
    set_param(dtc{k}, 'AttributesFormatString', sprintf('%%<RndMeth>, %%<ConvertRealWorld>\nlock: %%<LockScale>, Ts = %%<SampleTime>'));
end
sw = find_system(blk, f{:}, 'BlockType','Switch');
for k = 1:numel(sw), set_param(sw{k}, 'AttributesFormatString', sw_fmt()); end
end

function [idx, mb, vm, sh] = field_layout(E, nEl, start, len, order)
% frame bit f(v) of value bit v; Intel: f = start + v; Motorola (DBC): start = MSB, the
% field runs down within a byte and continues at bit 7 of the next byte
if strcmpi(order, 'Motorola')
    f = zeros(1, len); p = start;
    for v = len-1:-1:0
        f(v+1) = p;
        if mod(p, 8) == 0, p = p + 15; else, p = p - 1; end
    end
else
    f = start + (0:len-1);
end
if any(f >= E*nEl), error('lib_field:Range','Field (start %d, length %d, %s) exceeds the %d-bit input.', start, len, order, E*nEl); end
el = floor(f / E); b = mod(f, E); v = 0:len-1;
k = unique(el); idx = k; n = numel(k);   % idx: zero-based element indices
mb = zeros(1, n); vm = zeros(1, n); sh = zeros(1, n);
for i = 1:n
    s = el == k(i); mb(i) = sum(2.^b(s)); vm(i) = sum(2.^v(s)); d = b(s) - v(s);
    assert(all(d == d(1)), 'lib_field: field bits not contiguous within an element'); sh(i) = d(1);
end
end

function put(b, src, name, x, y, varargin)
h = 30; w = 50;
if contains(src, {'In1','Out1'}), h = 14; w = 30; end
add_block(src, [b '/' name], 'Position', [x y - h/2 x + w y + h/2], varargin{:});
end

function nl(b, src, dst, name)
% lines from an Inport show the propagated name; others get a label (branches: '' = none)
h = add_line(b, src, dst, 'autorouting', 'on');
if isempty(name), return; end
if strcmp(get_param(get_param(h,'SrcBlockHandle'),'BlockType'), 'Inport')
    set_param(get_param(h,'SrcPortHandle'), 'ShowPropagatedSignals', 'on');
else
    set_param(h, 'Name', name);
end
end

function tall(b, name, x, r1, s, varargin)
% Switch whose inputs u1/u2/u3 sit on rows r1, r1 + s, r1 + 2s (straight lines in)
add_block('simulink/Signal Routing/Switch', [b '/' name], 'Position', [x r1 - s/2 x + 50 r1 + 5*s/2], varargin{:});
end

function s = sw_fmt()
% Switch parameters MAB db_0140 wants displayed (found by bisecting the check)
s = sprintf('%%<Criteria>, threshold %%<Threshold>\nsame DT: %%<InputSameDT>, lock: %%<LockScale>\n%%<RndMeth>, ZC: %%<ZeroCross>, Ts = %%<SampleTime>');
end

function y = ifc(c, a, b)
if c, y = a; else, y = b; end
end
