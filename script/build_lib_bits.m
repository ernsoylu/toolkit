%BUILD_LIB_BITS Build lib/lib_bits.slx and its "Bits" entry in lib.slx. Re-run after
% changing a block (deletes and recreates lib_bits).
%   BitPack, BitUnpack, WordJoin, WordSplit : contents built by lib/bits_mask_init.m
%   BitFieldExtract, BitFieldInsert        : contents built by lib/field_mask_init.m
%   BitWrite, ByteSwap, StickyFlags        : fixed contents built below
%   Rotate, PopCount, Parity, FindFirstSet : fixed contents built below (u32 vector of copies)
% Part k = bits k*w .. k*w+w-1 of the word (bit0 / byte0 / word0 = least significant).

proj = currentProject; ld = fullfile(char(proj.RootFolder),'lib'); L = 'lib_bits';
if bdIsLoaded(L), close_system(L,0); end
f = fullfile(ld,[L '.slx']); if isfile(f), delete(f); end
new_system(L,'Library'); set_param(L,'EnableLBRepository','on');
W = {'32','16','8'};
wl = {'WordLength','popup','Word length [bit]','32',W; 'NumBits','edit','Number of bits N (1 .. word length)','32',[]};
pl = sprintf(['disp(ttl);\n' ...
    'for k = 1:numel(pl_in), port_label(''input'',k,pl_in{k}); end\n' ...
    'for k = 1:numel(pl_out), port_label(''output'',k,pl_out{k}); end']);

% ---- pack / unpack / join / split (ports follow the mask) ----
B = { % name       kind     description                                                              params  init args
 'BitPack'   'pack'   ['Packs N booleans into an unsigned integer: each bit_k is converted to the unsigned word type, ' ...
                       'then y = OR of (bit_k << k); no arithmetic on booleans. bit0 = least significant. ' ...
                       'Bits N .. word length-1 are 0. Output IntScal_u8/u16/u32.']                     wl  'WordLength, NumBits'
 'BitUnpack' 'unpack' ['Unpacks the low N bits of an unsigned integer (IntScal_u8/u16/u32) into booleans: ' ...
                       'bit_k = (u >> k) AND 1, bit0 = least significant.']                             wl  'WordLength, NumBits'
 'WordJoin'  'join'   ['Joins bytes or 16-bit words into a wider word: y = OR of (part_k << (k * part ' ...
                       'width)), byte0 / word0 = least significant.'] ...
                      {'Format','popup','Format','4 x u8 -> u32',{'4 x u8 -> u32','2 x u16 -> u32','2 x u8 -> u16'}}  'Format, []'
 'WordSplit' 'split'  ['Splits a word into bytes or 16-bit words: part_k = (u >> (k * part width)) AND ' ...
                       'mask, byte0 / word0 = least significant.'] ...
                      {'Format','popup','Format','u32 -> 4 x u8',{'u32 -> 4 x u8','u32 -> 2 x u16','u16 -> 2 x u8'}}  'Format, []'};
for i = 1:size(B,1)
    [nm, kind, desc, prm, args] = B{i,:};
    b = [L '/' nm]; x = 40 + (i-1)*170;
    add_masked_block(b, [x 40 x+110 160], desc, prm, sprintf(['%% shared: lib/bits_mask_init.m (checks, rebuilds ports when ' ...
        'the configuration changes)\n[ttl, pl_in, pl_out] = bits_mask_init(gcb, ''%s'', %s);'], kind, args), pl, 'on');
    if any(strcmp(kind,{'pack','unpack'})), bits_mask_init(b, kind, '32', 32); else, bits_mask_init(b, kind, prm{1,4}); end
end

% ---- bit fields (lib/field_mask_init.m, shared with lib_can) ----
fld = {'WordLength','popup','Word length [bit]','32',W; 'StartBit','edit','Start bit (LSB of the field)','0',[];
       'Length','edit','Length [bit] (1 .. 32)','8',[]; 'Signed','checkbox','Signed (two''s complement)','off',[]};
add_masked_block([L '/BitFieldExtract'], [720 200 830 260], ['Reads bits StartBit .. StartBit+Length-1 of an unsigned ' ...
    'word: y = (u >> StartBit) AND (2^Length - 1), sign-extended when Signed. Output type: auto = smallest IntScal ' ...
    'that holds the field, or any type (stored-integer conversion, e.g. NumScal0p01_u16 applies the factor 0.01).'], ...
    [fld; {'OutputType','text','Output data type (auto = smallest IntScal)','auto',[]}], ...
    sprintf(['%% shared: lib/field_mask_init.m (checks, rebuilds the contents when the configuration changes)\n' ...
    'ttl = field_mask_init(gcb, ''extract'', str2double(WordLength), 1, StartBit, Length, ''Intel'', Signed, OutputType);']), ...
    sprintf('disp(ttl);\nport_label(''input'',1,''u'');\nport_label(''output'',1,''y'');'), 'on');
field_mask_init([L '/BitFieldExtract'], 'extract', 32, 1, 0, 8, 'Intel', false, 'auto');
add_masked_block([L '/BitFieldInsert'], [890 200 1000 260], ['Writes value into bits StartBit .. StartBit+Length-1 ' ...
    'of an unsigned word, other bits unchanged: y = (u AND NOT m) OR ((value << StartBit) AND m), ' ...
    'm = (2^Length - 1) << StartBit. Signed: the two''s complement bits of value. The stored integer of value is written.'], fld, ...
    sprintf(['%% shared: lib/field_mask_init.m (checks, rebuilds the contents when the configuration changes)\n' ...
    'ttl = field_mask_init(gcb, ''insert'', str2double(WordLength), 1, StartBit, Length, ''Intel'', Signed, ''auto'');']), ...
    sprintf('disp(ttl);\nport_label(''input'',1,''u'');\nport_label(''input'',2,''value'');\nport_label(''output'',1,''y'');'), 'on');
field_mask_init([L '/BitFieldInsert'], 'insert', 32, 1, 0, 8, 'Intel', false, 'auto');

% ---- fixed contents ----
add_masked_block([L '/BitWrite'], [720 40 830 100], ['Writes the boolean v into bit k of an unsigned integer: ' ...
    'y = v ? (u OR 2^k) : (u AND NOT 2^k). Other bits unchanged; any IntScal_u8/u16/u32 word.'], ...
    {'BitIndex','edit','Bit index k','0',[]}, ...
    sprintf(['if ~(isscalar(BitIndex) && BitIndex == round(BitIndex) && BitIndex >= 0 && BitIndex <= 31)\n' ...
    '    error(''lib_bits:BitIndex'',''%%s: bit index must be an integer 0..31 (word length - 1).'', gcb); end']), ...
    sprintf(['disp(sprintf(''bit %%d := v'', BitIndex));\nport_label(''input'',1,''u'');\nport_label(''input'',2,''v'');\n' ...
    'port_label(''output'',1,''y'');']), 'off');
bitwrite([L '/BitWrite']);
add_masked_block([L '/ByteSwap'], [890 40 1000 100], ['Reverses the byte order of a 16- or 32-bit word ' ...
    '(Intel <-> Motorola): byte k moves to byte n-1-k. Each byte is masked first, then shifted: ' ...
    'y = OR of ((u AND (0xFF << 8k)) shifted by 8(2k-n+1) right).'], {'WordLength','popup','Word length [bit]','32',{'32','16'}}, ...
    sprintf(['n = str2double(WordLength)/8; k = 0:n-1; bm = 255*2.^(8*k); sh = 8*(2*k - n + 1);\n' ...
    '%% input type follows the word length (skipped in the locked library)\n' ...
    't = [''IntScal_u'' WordLength]; bd = bdroot(gcb);\n' ...
    'if ~(strcmp(get_param(bd,''BlockDiagramType''),''library'') && strcmp(get_param(bd,''Lock''),''on''))\n' ...
    '    for p = {''u'',''narrow''}, q = [gcb ''/'' p{1}]; ' ...
    'if ~strcmp(get_param(q,''OutDataTypeStr''), t), set_param(q,''OutDataTypeStr'',t); end, end\nend']), ...
    sprintf('disp([''swap u'' WordLength]);\nport_label(''input'',1,''u'');\nport_label(''output'',1,''y'');'), 'on');
byteswap([L '/ByteSwap']);
add_masked_block([L '/StickyFlags'], [1060 40 1170 100], ['Latches flag bits until cleared: ' ...
    'F = (F_prev OR flags_set) AND NOT flags_clr, F_prev = F one step earlier (initial value IC). flags_clr wins over flags_set ' ...
    'in the same step. Inherited sample time; IntScal_u8/u16/u32 words (word length).'], ...
    {'WordLength','popup','Word length [bit]','32',W; 'IC','edit','Initial flags IC','0',[]}, ...
    sprintf(['%% the flag type is set explicitly (the feedback loop cannot infer it; skipped in the locked library)\n' ...
    't = [''IntScal_u'' WordLength]; bd = bdroot(gcb);\n' ...
    'if ~(strcmp(get_param(bd,''BlockDiagramType''),''library'') && strcmp(get_param(bd,''Lock''),''on''))\n' ...
    '    for p = {''flags_set'',''flags_clr'',''F_type''}, q = [gcb ''/'' p{1}]; ' ...
    'if ~strcmp(get_param(q,''OutDataTypeStr''), t), set_param(q,''OutDataTypeStr'',t); end, end\nend']), sprintf(['disp(''sticky\\nflags'');\nport_label(''input'',1,''flags_set'');\nport_label(''input'',2,''flags_clr'');\n' ...
    'port_label(''output'',1,''F'');']), 'on');
sticky([L '/StickyFlags']);

% ---- word -> per-bit vector blocks (no loops, no MATLAB Function) ----
wlp = {'WordLength','popup','Word length [bit]','32',W};
add_masked_block([L '/Rotate'], [40 320 150 380], ['Rotates the bits of an unsigned word by Bits positions ' ...
    '(bits leaving one end enter at the other): left: y = ((u AND (2^(n-r) - 1)) << r) OR (u >> (n-r)), ' ...
    'right by r = left by n-r. Each part is masked before it is shifted; computed in u32.'], ...
    [wlp; {'Direction','popup','Direction','left',{'left','right'}; 'Bits','edit','Bits r (0 .. word length - 1)','1',[]}], ...
    sprintf(['n = str2double(WordLength);\n' ...
    'if ~(isscalar(Bits) && Bits == round(Bits) && Bits >= 0 && Bits < n)\n' ...
    '    error(''lib_bits:Bits'',''%%s: Bits must be an integer 0 .. %%d.'', gcb, n - 1); end\n' ...
    'r = Bits; if strcmp(Direction, ''right''), r = mod(n - r, n); end   %% as a left rotation\n' ...
    'lo = 2^(n - r) - 1; bm = [lo, 2^n - 1 - lo]; sh = [-r, mod(n - r, n)];   %% shift: negative = left\n' ...
    '%s'], typeset({'u','narrow'})), ...
    sprintf('disp(sprintf(''rotate %%s %%d'', Direction, Bits));\nport_label(''input'',1,''u'');\nport_label(''output'',1,''y'');'), 'on');
rotate([L '/Rotate']);
bp = {'PopCount', 'Number of set bits of an unsigned word: y = sum of ((u >> k) AND 1), k = 0 .. n-1. Output IntScal_u8.', 'bit_count';
      'Parity',   'Parity of an unsigned word: y = XOR of all bits (true when the number of set bits is odd).', 'odd';
      'FindFirstSet', ['Index of the lowest set bit of an unsigned word (= number of trailing zeros): y = min over k of ' ...
                      '(bit k set ? k : n), so y = n (word length) when u = 0. Output IntScal_u8.'], 'idx'};
for i = 1:size(bp,1)
    b = [L '/' bp{i,1}]; x = 210 + (i-1)*170;
    add_masked_block(b, [x 320 x+110 380], bp{i,2}, wlp, ...
        sprintf('n = str2double(WordLength); sh = 0:n-1; idx = 0:n-1;   %% shift: positive = right\n%s', typeset({'u'})), ...
        sprintf('disp([''%s\\nu'' WordLength]);\nport_label(''input'',1,''u'');\nport_label(''output'',1,''%s'');', ...
        lower(bp{i,1}), bp{i,3}), 'on');
    bitcount(b, bp{i,1}, bp{i,3});
end

% ---- layout, after the mask inits (BitPack / BitUnpack grow with their 32 ports): the two tall
% blocks left (110 wide), the others in a grid of 130-wide columns (PopCount's icon and bit_count
% label need it), one centre line per row (row 1 words, row 2 bits and fields, row 3 bit counting)
lay = {'BitPack' 40 0;  'BitUnpack' 210 0; ...
       'WordJoin' 380 75;  'WordSplit' 570 75;        'ByteSwap' 760 75;       'Rotate' 950 75; ...
       'BitWrite' 380 200; 'BitFieldExtract' 570 200; 'BitFieldInsert' 760 200; 'StickyFlags' 950 200; ...
       'PopCount' 380 325; 'Parity' 570 325;          'FindFirstSet' 760 325};
for k = 1:size(lay,1)
    b = [L '/' lay{k,1}]; p = get_param(b,'Position'); h = p(4) - p(2);
    y0 = 40; w = 110; if lay{k,3} > 0, y0 = lay{k,3} - round(h/2); w = 130; end   % 0: tall, top-aligned
    set_param(b, 'Position', [lay{k,2} y0 lay{k,2}+w y0+h]);
end

set_param(L,'Lock','on'); save_system(L, f); addFile(proj, f);

% ---- "Bits" entry in lib.slx (opens lib_bits)
load_system('lib'); set_param('lib','Lock','off');
e = 'lib/Bits'; if getSimulinkBlockHandle(e) > 0, delete_block(e); end
add_block('built-in/Subsystem', e, 'Position',[420 60 540 140], 'OpenFcn', L, ...
    'Description',['Opens lib_bits: BitPack, BitUnpack, WordJoin, WordSplit, BitWrite, ByteSwap, ' ...
    'StickyFlags, BitFieldExtract, BitFieldInsert, Rotate, PopCount, Parity, FindFirstSet.']);
mk = Simulink.Mask.create(e); mk.Display = 'disp(''Bits\npack, fields, flags'')';
set_param('lib','Lock','on'); save_system('lib');
fprintf('%s: %d blocks\n', L, size(B,1) + 9);

% ======================================================================
function bitwrite(b)
put(b, 'simulink/Sources/In1', 'u', 20, 20); put(b, 'simulink/Sources/In1', 'v', 20, 100, 'OutDataTypeStr', 'boolean');
put(b, 'simulink/Logic and Bit Operations/Bit Set', 'set_bit', 160, 20, 'iBit', 'BitIndex');
put(b, 'simulink/Logic and Bit Operations/Bit Clear', 'clear_bit', 160, 180, 'iBit', 'BitIndex');
add_block('simulink/Signal Routing/Switch', [b '/select'], 'Position', [300 -20 350 220], 'Criteria', 'u2 ~= 0', 'AttributesFormatString', sw_fmt());
put(b, 'simulink/Sinks/Out1', 'y', 440, 100);
nl(b, 'u/1', 'set_bit/1', 'u'); nl(b, 'u/1', 'clear_bit/1', ''); nl(b, 'v/1', 'select/2', 'v');
nl(b, 'set_bit/1', 'select/1', 'u_set'); nl(b, 'clear_bit/1', 'select/3', 'u_cleared'); nl(b, 'select/1', 'y/1', 'y');
note(b, 'u (IntScal_u8/u16/u32), v (boolean)', 'y = v ? (u OR 2^k) : (u AND NOT 2^k), k = BitIndex.', 'y (type of u)');
end

function byteswap(b)
% shifts in u32 (a u16 shift is promoted to signed int: generated as multiply / asr), narrow at the end
dtc = {'AttributesFormatString', sprintf('%%<RndMeth>, %%<ConvertRealWorld>\nlock: %%<LockScale>, Ts = %%<SampleTime>')};
put(b, 'simulink/Sources/In1', 'u', 20, 60, 'OutDataTypeStr', 'IntScal_u32');
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'widen', 120, 60, 'OutDataTypeStr', 'IntScal_u32', dtc{:});
put(b, 'simulink/Signal Routing/Selector', 'repeat', 240, 60, 'IndexMode', 'Zero-based', 'IndexOptionArray', {'Index vector (dialog)'}, ...
    'IndexParamArray', {'zeros(1, n)'}, 'InputPortWidth', '1');
put(b, 'simulink/Logic and Bit Operations/Bitwise Operator', 'byte_bits', 360, 60, 'logicop','AND','UseBitMask','on','BitMask','bm');
put(b, 'simulink/Logic and Bit Operations/Shift Arithmetic', 'swap', 480, 60, 'BitShiftNumberSource','Dialog', ...
    'BitShiftDirection','Bidirectional','BitShiftNumber','sh');
put(b, 'simulink/Logic and Bit Operations/Bitwise Operator', 'or_bytes', 600, 60, 'logicop','OR','UseBitMask','off','NumInputPorts','1');
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'narrow', 720, 60, 'OutDataTypeStr', 'IntScal_u32', dtc{:});
put(b, 'simulink/Sinks/Out1', 'y', 840, 60);
nl(b, 'u/1', 'widen/1', 'u'); nl(b, 'widen/1', 'repeat/1', 'u_wide'); nl(b, 'repeat/1', 'byte_bits/1', 'u_copies');
nl(b, 'byte_bits/1', 'swap/1', 'bytes'); nl(b, 'swap/1', 'or_bytes/1', 'bytes_swapped'); nl(b, 'or_bytes/1', 'narrow/1', 'y_wide');
nl(b, 'narrow/1', 'y/1', 'y');
note(b, 'u (IntScal_u16/u32)', ['byte_k = u AND (0xFF << 8k), shifted by 8(2k-n+1) (positive = right), y = OR of the bytes; ' ...
    'computed in u32.'], 'y (type of u)');
end

function sticky(b)
put(b, 'simulink/Sources/In1', 'flags_set', 20, 60, 'OutDataTypeStr', 'IntScal_u32');
put(b, 'simulink/Sources/In1', 'flags_clr', 20, 140, 'OutDataTypeStr', 'IntScal_u32');
put(b, 'simulink/Logic and Bit Operations/Bitwise Operator', 'collect', 140, 60, 'logicop','OR','UseBitMask','off','NumInputPorts','2');
put(b, 'simulink/Logic and Bit Operations/Bitwise Operator', 'not_clr', 140, 140, 'logicop','NOT');
put(b, 'simulink/Logic and Bit Operations/Bitwise Operator', 'apply_clr', 280, 80, 'logicop','AND','UseBitMask','off','NumInputPorts','2');
put(b, 'simulink/Discrete/Unit Delay', 'F_prev', 340, -20, 'InitialCondition', 'IC', 'SampleTime', '-1', ...
    'AttributesFormatString', sprintf('IC = %%<InitialCondition>\nTs = %%<SampleTime>'), 'Orientation', 'left');
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'F_type', 420, 80, 'OutDataTypeStr', 'IntScal_u32', ...
    'AttributesFormatString', sprintf('%%<RndMeth>, %%<ConvertRealWorld>\nlock: %%<LockScale>, Ts = %%<SampleTime>'));
put(b, 'simulink/Sinks/Out1', 'F', 540, 80);
nl(b, 'flags_set/1', 'collect/2', 'flags_set'); nl(b, 'flags_clr/1', 'not_clr/1', 'flags_clr');
nl(b, 'collect/1', 'apply_clr/1', 'flags_or'); nl(b, 'not_clr/1', 'apply_clr/2', 'keep'); nl(b, 'apply_clr/1', 'F_type/1', 'flags');
nl(b, 'F_type/1', 'F/1', 'F'); nl(b, 'F_type/1', 'F_prev/1', ''); nl(b, 'F_prev/1', 'collect/1', 'F_prev');
note(b, 'flags_set, flags_clr (IntScal_u<word length>)', ['F = (F_prev OR flags_set) AND NOT flags_clr; F_prev = F of the previous step ' ...
    '(IC at start). F_type fixes the loop type (no code).'], 'F (IntScal_u<word length>)');
end

function rotate(b)
% two copies of u: low part masked then shifted left by r, high part masked then shifted right by n-r
copies(b, 2, {'parts','and'; 'move_parts','shift'});
put(b, 'simulink/Logic and Bit Operations/Bitwise Operator', 'or_parts', 600, 60, 'logicop','OR','UseBitMask','off','NumInputPorts','1');
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'narrow', 720, 60, 'OutDataTypeStr', 'IntScal_u32', 'AttributesFormatString', dtc_fmt());
put(b, 'simulink/Sinks/Out1', 'y', 840, 60);
nl(b, 'move_parts/1', 'or_parts/1', 'parts_moved'); nl(b, 'or_parts/1', 'narrow/1', 'y_wide'); nl(b, 'narrow/1', 'y/1', 'y');
note(b, 'u (IntScal_u<word length>)', ['part 1 = (u AND (2^(n-r) - 1)) << r, part 2 = (u AND NOT (2^(n-r) - 1)) >> (n-r), ' ...
    'y = part 1 OR part 2 (r = left rotation, right by r = left by n-r); computed in u32.'], 'y (type of u)');
end

function bitcount(b, kind, out)
% n copies of u, copy k shifted right by k and masked to bit 0: the bits of u as a u32 vector
copies(b, 'n', {'shift_down','shift'; 'bit_k','and'});
set_param([b '/bit_k'], 'BitMask', '1');
switch kind
    case 'PopCount'
        % inherited sum type (jc_0651), narrowed by a conversion (the count is at most 32)
        put(b, 'simulink/Math Operations/Sum of Elements', 'count_bits', 600, 60, 'SaturateOnIntegerOverflow', 'off', ...
            'AttributesFormatString', sprintf(['%%<CollapseMode>, dim %%<CollapseDim>, same DT: %%<InputSameDT>\n' ...
            'acc: %%<AccumDataTypeStr>, lock: %%<LockScale>\n%%<RndMeth>, Ts = %%<SampleTime>']));
        put(b, 'simulink/Signal Attributes/Data Type Conversion', 'narrow', 720, 60, 'OutDataTypeStr', 'IntScal_u8', 'AttributesFormatString', dtc_fmt());
        put(b, 'simulink/Sinks/Out1', out, 840, 60);
        nl(b, 'bit_k/1', 'count_bits/1', 'bits'); nl(b, 'count_bits/1', 'narrow/1', 'sum_wide'); nl(b, 'narrow/1', [out '/1'], out);
        d = 'bit_k = (u >> k) AND 1, y = sum of bit_k (u32 sum, narrowed to IntScal_u8: at most 32).';
        o = 'bit_count (IntScal_u8)';
    case 'Parity'
        put(b, 'simulink/Logic and Bit Operations/Bitwise Operator', 'xor_bits', 600, 60, 'logicop','XOR','UseBitMask','off','NumInputPorts','1');
        put(b, 'simulink/Signal Attributes/Data Type Conversion', 'is_odd', 720, 60, 'OutDataTypeStr', 'boolean', 'AttributesFormatString', dtc_fmt());
        put(b, 'simulink/Sinks/Out1', out, 840, 60);
        nl(b, 'bit_k/1', 'xor_bits/1', 'bits'); nl(b, 'xor_bits/1', 'is_odd/1', 'parity_bit'); nl(b, 'is_odd/1', [out '/1'], out);
        d = 'bit_k = (u >> k) AND 1, y = (XOR of bit_k) ~= 0.';
        o = 'odd (boolean)';
    case 'FindFirstSet'
        % per bit: k if set, else n; the minimum is the lowest set bit (n when u = 0)
        put(b, 'simulink/Signal Attributes/Data Type Conversion', 'is_set', 600, 60, 'OutDataTypeStr', 'boolean', 'AttributesFormatString', dtc_fmt());
        cf = {'OutDataTypeStr', 'IntScal_u8', 'AttributesFormatString', sprintf(['%%<OutDataTypeStr>, 1-D: %%<VectorParams1D>\n' ...
            '%%<SamplingMode>, lock: %%<LockScale>\nTs = %%<SampleTime>, frame %%<FramePeriod>'])};
        put(b, 'simulink/Sources/Constant', 'bit_index', 600, -20, 'Value', 'idx', cf{:});
        put(b, 'simulink/Sources/Constant', 'not_found', 600, 140, 'Value', 'n', cf{:});
        add_block('simulink/Signal Routing/Switch', [b '/candidate'], 'Position', [720 -60 770 180], 'Criteria', 'u2 ~= 0', ...
            'AttributesFormatString', sw_fmt());
        put(b, 'simulink/Math Operations/MinMax', 'lowest', 840, 60, 'Function', 'min', 'Inputs', '1', 'AttributesFormatString', ...
            sprintf('%%<Function>, same DT: %%<InputSameDT>\nlock: %%<LockScale>, %%<RndMeth>\nZC: %%<ZeroCross>, Ts = %%<SampleTime>'));
        put(b, 'simulink/Sinks/Out1', out, 960, 60);
        nl(b, 'bit_k/1', 'is_set/1', 'bits'); nl(b, 'bit_index/1', 'candidate/1', 'bit_index'); nl(b, 'is_set/1', 'candidate/2', 'bit_set');
        nl(b, 'not_found/1', 'candidate/3', 'not_found'); nl(b, 'candidate/1', 'lowest/1', 'candidates'); nl(b, 'lowest/1', [out '/1'], out);
        d = 'bit_k = (u >> k) AND 1, candidate_k = bit_k ? k : n, y = min of candidate_k (n when u = 0).';
        o = 'idx (IntScal_u8)';
end
note(b, 'u (IntScal_u<word length>)', d, o);
end

function copies(b, n, ops)
% common front: u -> u32 -> n copies -> ops{1} -> ops{2} ('and' = AND bm, 'shift' = shift by sh)
% (u16/u8 shifts are promoted to signed int, so everything runs in u32)
if isnumeric(n), n = num2str(n); end
put(b, 'simulink/Sources/In1', 'u', 20, 60, 'OutDataTypeStr', 'IntScal_u32');
put(b, 'simulink/Signal Attributes/Data Type Conversion', 'widen', 120, 60, 'OutDataTypeStr', 'IntScal_u32', 'AttributesFormatString', dtc_fmt());
put(b, 'simulink/Signal Routing/Selector', 'repeat', 240, 60, 'IndexMode', 'Zero-based', 'IndexOptionArray', {'Index vector (dialog)'}, ...
    'IndexParamArray', {sprintf('zeros(1, %s)', n)}, 'InputPortWidth', '1');
for k = 1:2
    x = 240 + 120*k;
    if strcmp(ops{k,2}, 'and')
        put(b, 'simulink/Logic and Bit Operations/Bitwise Operator', ops{k,1}, x, 60, 'logicop','AND','UseBitMask','on','BitMask','bm');
    else
        put(b, 'simulink/Logic and Bit Operations/Shift Arithmetic', ops{k,1}, x, 60, 'BitShiftNumberSource','Dialog', ...
            'BitShiftDirection','Bidirectional','BitShiftNumber','sh');
    end
end
nl(b, 'u/1', 'widen/1', 'u'); nl(b, 'widen/1', 'repeat/1', 'u_wide'); nl(b, 'repeat/1', [ops{1,1} '/1'], 'u_copies');
nl(b, [ops{1,1} '/1'], [ops{2,1} '/1'], ops{1,1});
end

function s = typeset(p)
% mask init: input (and narrow) type follows the word length (skipped in the locked library)
s = sprintf(['t = [''IntScal_u'' WordLength]; bd = bdroot(gcb);\n' ...
    'if ~(strcmp(get_param(bd,''BlockDiagramType''),''library'') && strcmp(get_param(bd,''Lock''),''on''))\n' ...
    '    for p = {%s}, q = [gcb ''/'' p{1}]; ' ...
    'if ~strcmp(get_param(q,''OutDataTypeStr''), t), set_param(q,''OutDataTypeStr'',t); end, end\nend'], ...
    strjoin(strcat('''', p, ''''), ','));
end

function s = sw_fmt()
% MAB db_0140: Switch parameters shown under the block
s = sprintf('%%<Criteria>, threshold %%<Threshold>\nsame DT: %%<InputSameDT>, lock: %%<LockScale>\n%%<RndMeth>, ZC: %%<ZeroCross>, Ts = %%<SampleTime>');
end

function s = dtc_fmt()
s = sprintf('%%<RndMeth>, %%<ConvertRealWorld>\nlock: %%<LockScale>, Ts = %%<SampleTime>');
end

function put(b, src, name, x, y, varargin)
h = 30; w = 50; if contains(src, {'In1','Out1'}), h = 14; w = 30; end
add_block(src, [b '/' name], 'Position', [x y - h/2 x + w y + h/2], varargin{:});
end

function nl(b, src, dst, name)
% lines from an Inport show the propagated name; others get a label ('' = branch, no label)
h = add_line(b, src, dst, 'autorouting', 'on');
if isempty(name), return; end
if strcmp(get_param(get_param(h,'SrcBlockHandle'),'BlockType'), 'Inport')
    set_param(get_param(h,'SrcPortHandle'), 'ShowPropagatedSignals', 'on');
else
    set_param(h, 'Name', name);
end
end

function note(b, in, d, out)
% MAB jc_0603: tags in the order Input:/Description:/Output:
a = Simulink.Annotation([b '/description']); a.Text = sprintf('Input: %s\nDescription: %s\nOutput: %s', in, d, out);
a.HorizontalAlignment = 'left'; a.Position = [20 -80 460 -40];
end
