%BUILD_LIB_CAN Build lib/lib_can.slx (CanSignalUnpack, CanSignalPack, Crc8, Crc16,
% AliveCounter, AliveCheck) and its "CAN" entry in lib.slx. Re-run after changing a block
% (deletes and recreates lib_can). Also creates the AliveStatus enum in enums.sldd if missing.
% Contents are built by the shared field engine lib/field_mask_init.m (also used by the
% lib_bits field blocks). Signal layout as in a DBC file: start bit, length, byte order
% (Intel = little-endian, start = LSB; Motorola = big-endian, start = MSB, Vector
% numbering), signed / unsigned. Frame = IntScal_u8 vector, 8 bytes (CAN) up to 64 (CAN FD).

proj = currentProject; ld = fullfile(char(proj.RootFolder),'lib'); L = 'lib_can';
if bdIsLoaded(L), close_system(L,0); end
f = fullfile(ld,[L '.slx']); if isfile(f), delete(f); end
new_system(L,'Library'); set_param(L,'EnableLBRepository','on');
sig = {'FrameBytes','edit','Frame length [byte] (8 = CAN, up to 64 = CAN FD)','8',[];
       'StartBit','edit','Start bit (DBC: Intel = LSB, Motorola = MSB)','0',[];
       'Length','edit','Length [bit] (1 .. 32)','8',[];
       'ByteOrder','popup','Byte order','Intel',{'Intel','Motorola'};
       'Signed','checkbox','Signed (two''s complement)','off',[]};
hdr = '%% shared: lib/field_mask_init.m (checks, rebuilds the contents when the configuration changes)\n';

add_masked_block([L '/CanSignalUnpack'], [40 40 160 110], ['Reads one signal from a CAN / CAN FD frame ' ...
    '(IntScal_u8 vector) as defined in a DBC file: start bit, length, Intel / Motorola byte order, signed. ' ...
    'Output type: auto = smallest IntScal that holds the raw value, or a type whose scaling matches the DBC ' ...
    'factor (zero offset), e.g. NumScal0p01_u16 for factor 0.01: the raw value becomes the stored integer, so ' ...
    'the physical value costs no arithmetic.'], ...
    [sig; {'OutputType','text','Output data type (auto = smallest IntScal)','auto',[]}], ...
    sprintf([hdr 'ttl = field_mask_init(gcb, ''extract'', 8, FrameBytes, StartBit, Length, ByteOrder, Signed, OutputType);']), ...
    sprintf('disp(ttl);\nport_label(''input'',1,''frame'');\nport_label(''output'',1,''value'');'), 'on');
field_mask_init([L '/CanSignalUnpack'], 'extract', 8, 8, 0, 8, 'Intel', false, 'auto');

add_masked_block([L '/CanSignalPack'], [240 40 360 110], ['Writes one signal into a CAN / CAN FD frame ' ...
    '(IntScal_u8 vector), other bits unchanged, as defined in a DBC file: start bit, length, Intel / Motorola ' ...
    'byte order, signed. The stored integer of value is written (a NumScal type with the DBC factor gives the ' ...
    'raw value directly).'], sig, ...
    sprintf([hdr 'ttl = field_mask_init(gcb, ''insert'', 8, FrameBytes, StartBit, Length, ByteOrder, Signed, ''auto'');']), ...
    sprintf('disp(ttl);\nport_label(''input'',1,''frame'');\nport_label(''input'',2,''value'');\nport_label(''output'',1,''frame_out'');'), 'on');
field_mask_init([L '/CanSignalPack'], 'insert', 8, 8, 0, 8, 'Intel', false, 'auto');

% ---- AliveStatus enum (enums.sldd), first value = safe default; recreated when the values
% change (then clear work/codegen + work/cache: enums.h in slprj still has the old values) ----
dd = Simulink.data.dictionary.open('enums.sldd'); sec = getSection(dd,'Design Data');
nm = {'FIRST_MESSAGE','OK','OK_SOME_LOST','REPEATED','NO_NEW_DATA','WRONG_SEQUENCE'};   % no MATLAB words (jc_0900)
have = {};
if exist(sec,'AliveStatus'), ev = getValue(getEntry(sec,'AliveStatus')); have = {ev.Enumerals.Name}; end
if ~isequal(have, nm)
    if ~isempty(have), deleteEntry(sec,'AliveStatus'); end
    ed = Simulink.data.dictionary.EnumTypeDefinition;
    for k = 1:numel(nm), appendEnumeral(ed, nm{k}, k-1, ''); end
    removeEnumeral(ed, 1);
    ed.StorageType = 'uint8'; ed.DataScope = 'Exported'; ed.HeaderFile = 'enums.h';
    ed.AddClassNameToEnumNames = true; ed.Description = 'Alive counter check result of the lib_can AliveCheck block';
    addEntry(sec, 'AliveStatus', ed); saveChanges(dd);
end

% ---- CRC (table driven, MSB first; defaults = AUTOSAR Crc_CalculateCRC8 / 8H2F / 16) ----
crcinit = ['if ~(isscalar(StartValue) && StartValue == round(StartValue) && StartValue >= 0 && StartValue < 2^W && ' ...
    'isscalar(XorOut) && XorOut == round(XorOut) && XorOut >= 0 && XorOut < 2^W)\n' ...
    '    error(''lib_can:Crc'',''%%s: start value and XorOut must be integers 0 .. 2^%%d - 1.'', gcb, W); end\n' ...
    'T = crc_table(P, W); t = sprintf(''uint%%d'', W);   %% integer constants in the code\n' ...
    'StartValue = cast(StartValue, t); XorOut = cast(XorOut, t);\n' ...
    'T_hi = uint8(floor(double(T) / 256)); T_lo = uint8(mod(double(T), 256));   %% CRC-16: byte tables\n' ...
    'StartHi = uint8(floor(double(StartValue) / 256)); StartLo = uint8(mod(double(StartValue), 256));'];
add_masked_block([L '/Crc8'], [40 160 160 230], ['CRC-8 over all bytes of the input (IntScal_u8 vector), ' ...
    'MSB first, table driven: crc = StartValue; per byte crc = T(crc XOR byte); result crc XOR XorOut. ' ...
    'SAE J1850 (0x1D, start 0xFF, XorOut 0xFF, check 0x4B) = AUTOSAR Crc_CalculateCRC8; 8H2F (0x2F, ' ...
    'start 0xFF, XorOut 0xFF, check 0xDF) = Crc_CalculateCRC8H2F. Select the bytes with a Selector.'], ...
    {'Polynomial','popup','Polynomial','SAE J1850 (0x1D)',{'SAE J1850 (0x1D)','8H2F (0x2F)'};
     'StartValue','edit','Start value','0xFF',[]; 'XorOut','edit','Final XOR value','0xFF',[]}, ...
    sprintf(['W = 8; P = hex2dec(regexp(Polynomial, ''(?<=0x)\\w+'', ''match'', ''once''));\n' crcinit]), ...
    sprintf('disp(''CRC-8'');\nport_label(''input'',1,''bytes'');\nport_label(''output'',1,''crc'');'), 'off');
crc([L '/Crc8'], 8);
add_masked_block([L '/Crc16'], [240 160 360 230], ['CRC-16 CCITT-FALSE (0x1021) over all bytes of the input ' ...
    '(IntScal_u8 vector), MSB first, table driven: crc = StartValue; per byte crc = T(high byte XOR byte) XOR ' ...
    '(crc << 8); result crc XOR XorOut. Defaults start 0xFFFF, XorOut 0 (check 0x29B1) = AUTOSAR ' ...
    'Crc_CalculateCRC16.'], ...
    {'StartValue','edit','Start value','0xFFFF',[]; 'XorOut','edit','Final XOR value','0x0000',[]}, ...
    sprintf(['W = 16; P = hex2dec(''1021'');\n' crcinit]), ...
    sprintf('disp(''CRC-16\\nCCITT'');\nport_label(''input'',1,''bytes'');\nport_label(''output'',1,''crc'');'), 'off');
crc([L '/Crc16'], 16);

% ---- alive counter (sender) / alive check (receiver) ----
cmax = ['if ~(isscalar(CounterMax) && CounterMax == round(CounterMax) && CounterMax >= 1 && CounterMax <= 255)' newline ...
        '    error(''lib_can:CounterMax'',''%s: counter maximum must be an integer 1 .. 255.'', gcb); end' newline];
add_masked_block([L '/AliveCounter'], [40 280 160 350], ['Rolling alive counter for a sent message: ' ...
    '0, 1, .., CounterMax, 0, .. (one step per execution, starts at 0). Output uint8.'], ...
    {'CounterMax','edit','Counter maximum (1 .. 255)','14',[]; 'Ts','edit','Sample time [s] (-1 = inherited)','-1',[]}, ...
    [cmax 'CounterMax = uint8(CounterMax);   % integer constant in the code'], ...
    sprintf('disp(sprintf(''alive\\n0..%%d'', CounterMax));\nport_label(''output'',1,''counter'');'), 'off');
alive_counter([L '/AliveCounter']);
add_masked_block([L '/AliveCheck'], [240 280 360 350], ['Checks the alive counter of a received message ' ...
    '(wraps after CounterMax). rx = new message this step. Status (AliveStatus): NO_NEW_DATA (rx false, ' ...
    'reference kept); WRONG_SEQUENCE if counter > CounterMax (reference kept); FIRST_MESSAGE for the first ' ...
    'message; then with d = (counter - previous) mod (CounterMax + 1): REPEATED (d = 0), OK (d = 1), ' ...
    'OK_SOME_LOST (2 .. MaxDelta), WRONG_SEQUENCE (d > MaxDelta, resynchronises to the new counter).'], ...
    {'CounterMax','edit','Counter maximum (1 .. 255)','14',[]; 'MaxDelta','edit','Largest accepted jump MaxDelta (1 .. counter maximum)','1',[]}, ...
    [cmax 'if ~(isscalar(MaxDelta) && MaxDelta == round(MaxDelta) && MaxDelta >= 1 && MaxDelta <= CounterMax)' newline ...
     '    error(''lib_can:MaxDelta'',''%s: MaxDelta must be an integer 1 .. counter maximum.'', gcb); end' newline ...
     'CounterMax = uint8(CounterMax); MaxDelta = uint8(MaxDelta);   % integer constants in the code'], ...
    sprintf('disp(sprintf(''alive check\\n0..%%d, jump <= %%d'', CounterMax, MaxDelta));\nport_label(''input'',1,''counter'');\nport_label(''input'',2,''rx'');\nport_label(''output'',1,''status'');'), 'off');
alive_check([L '/AliveCheck']);

set_param(L,'Lock','on'); save_system(L, f); addFile(proj, f);

% ---- "CAN" entry in lib.slx (opens lib_can)
load_system('lib'); set_param('lib','Lock','off');
e = 'lib/CAN'; if getSimulinkBlockHandle(e) > 0, delete_block(e); end
add_block('built-in/Subsystem', e, 'Position',[600 60 720 140], 'OpenFcn', L, ...
    'Description','Opens lib_can: CanSignalUnpack, CanSignalPack (DBC signal layout), Crc8, Crc16, AliveCounter, AliveCheck.');
mk = Simulink.Mask.create(e); mk.Display = 'disp(''CAN\nsignals, CRC, alive'')';
set_param('lib','Lock','on'); save_system('lib');
fprintf('%s: 6 blocks\n', L);

% ======================================================================
function crc(b, w)
% MATLAB Function code in the style MAB asks for: header (mp_0032), every function result
% in a variable (mp_0040), plain variable indices (mp_0046), integer loop counter (hisl_0102).
% CRC-16 keeps the register as two bytes with two byte tables: no shifts in the loop (hisl_0073).
put(b, 'simulink/Sources/In1', 'bytes', 20, 60, 'OutDataTypeStr', 'IntScal_u8');
if w == 8
    body = {'one = uint16(1);'
            'm = numel(bytes);'
            'n = int32(m);'
            'c = StartValue;'
            'for k = 1:n'
            '    pos = bitxor(c, bytes(k));'
            '    pos1 = uint16(pos);'
            '    pos1 = pos1 + one;'
            '    c = T(pos1);'
            'end'
            'crc = bitxor(c, XorOut);'};
    prm = {'T','StartValue','XorOut'};
    args = {'bytes (uint8 vector), T (256-entry uint8 table, lib/crc_table.m),'
            'StartValue, XorOut (uint8 constants from the mask)'};
    proc = {'c = StartValue; per byte c = T(c XOR byte); crc = c XOR XorOut (uint8 only)'};
else
    body = {'one = uint16(1);'
            'm = numel(bytes);'
            'n = int32(m);'
            'hi = StartHi;'
            'lo = StartLo;'
            'for k = 1:n'
            '    pos = bitxor(hi, bytes(k));'
            '    pos1 = uint16(pos);'
            '    pos1 = pos1 + one;'
            '    t_hi = T_hi(pos1);'
            '    hi = bitxor(lo, t_hi);'
            '    lo = T_lo(pos1);'
            'end'
            'hi32 = uint32(hi);'
            'byte_scale = uint32(256);'
            'hi_up = hi32 * byte_scale;'
            'lo32 = uint32(lo);'
            'c = bitor(hi_up, lo32);'
            'c16 = uint16(c);'
            'crc = bitxor(c16, XorOut);'};
    prm = {'T_hi','T_lo','StartHi','StartLo','XorOut'};
    args = {'bytes (uint8 vector), T_hi / T_lo (high / low bytes of the 256-entry table,'
            'lib/crc_table.m), StartHi / StartLo (start value bytes), XorOut (uint16 constant)'};
    proc = {'register hi:lo = start value; per byte p = hi XOR byte, hi = lo XOR T_hi(p),'
            'lo = T_lo(p) (= register << 8 XOR T(p)); crc = (hi * 256 + lo) XOR XorOut'};
end
code = strjoin([{['function crc = crc_calc(bytes, ' strjoin(prm, ', ') ')']}; ...
    header(sprintf('CRC-%d of the input bytes, MSB first, table driven', w), proc, args, sprintf('crc (uint%d)', w)); ...
    {'%#codegen'}; body], newline);
mfcn(b, 'crc_calc', [140 40 240 80], code, prm, {'crc', sprintf('uint%d', w)});
put(b, 'simulink/Sinks/Out1', 'crc', 320, 60);
nl(b, 'bytes/1', 'crc_calc/1', 'bytes'); nl(b, 'crc_calc/1', 'crc/1', 'crc');
note(b, 'bytes (IntScal_u8 vector)', ['crc = StartValue; per byte: crc = T(top byte of crc XOR byte) XOR (crc << 8) ' ...
    '(table T from the polynomial, lib/crc_table.m); crc XOR XorOut.'], sprintf('crc (uint%d)', w));
end

function h = header(over, proc, args, ret)
% MAB mp_0032: each item on its own line, its text on the following lines
h = [{'% Overview'; ['%   ' over]; '% Processing content'}; strcat({'%   '}, proc); {'% Arguments'}; ...
     strcat({'%   '}, args); {'% Return value'; ['%   ' ret]; '% Change history'; '%   2026-12-04 created (script/build_lib_can.m)'}];
end

function alive_counter(b)
code = strjoin([{'function counter_next = next_count(counter, CounterMax)'}; ...
    header('next value of a rolling alive counter 0 .. CounterMax', {'counter_next = 0 after CounterMax, else counter + 1'}, ...
        {'counter (uint8, current value), CounterMax (uint8 constant from the mask)'}, 'counter_next (uint8)'); ...
    {'%#codegen'
    'if counter >= CounterMax'
    '    counter_next = uint8(0);'
    'else'
    '    one = uint8(1);'
    '    counter_next = counter + one;'
    'end'}], newline);
mfcn(b, 'next_count', [120 40 220 80], code, {'CounterMax'}, {'counter_next','uint8'});
add_block('simulink/Discrete/Unit Delay', [b '/counter_reg'], 'Position', [280 45 320 75], 'InitialCondition', '0', ...
    'SampleTime', 'Ts', 'AttributesFormatString', sprintf('IC = %%<InitialCondition>\nTs = %%<SampleTime>'));
put(b, 'simulink/Sinks/Out1', 'counter', 420, 60);
nl(b, 'next_count/1', 'counter_reg/1', ''); nl(b, 'counter_reg/1', 'counter/1', 'counter');
nl(b, 'counter_reg/1', 'next_count/1', '');
note(b, '-', 'counter = 0, 1, .., CounterMax, 0, ..: counter_reg holds the value sent this step, next_count the next one.', 'counter (uint8)');
end

function alive_check(b)
% function block tall enough that inputs 1..4 sit on rows 67.5 / 142.5 / 217.5 / 292.5 (straight
% lines); the unit delays sit left of it, so their labelled lines run left to right (db_0097)
put(b, 'simulink/Sources/In1', 'counter', 20, 67.5, 'OutDataTypeStr', 'IntScal_u8');
put(b, 'simulink/Sources/In1', 'rx', 20, 142.5, 'OutDataTypeStr', 'boolean');
code = strjoin([{'function [status, prev_next, valid_next] = alive_eval(counter, rx, prev_cnt, ref_valid, CounterMax, MaxDelta)'}; ...
    header('checks one received alive counter against the previous one', ...
        {'NO_NEW_DATA without rx; WRONG_SEQUENCE above CounterMax; FIRST_MESSAGE without reference;'
         'else d = (counter - prev_cnt) mod (CounterMax + 1): 0 REPEATED, 1 OK, <= MaxDelta'
         'OK_SOME_LOST, else WRONG_SEQUENCE. uint8 math, no wrap (prev_cnt <= CounterMax).'}, ...
        {'counter (uint8), rx (boolean), prev_cnt / ref_valid (reference of the previous step),'
         'CounterMax / MaxDelta (uint8 constants from the mask)'}, ...
        'status (AliveStatus), prev_next / valid_next (reference for the next step)'); ...
    {'%#codegen'
    'prev_next = prev_cnt;'
    'valid_next = ref_valid;'
    'if ~rx'
    '    status = AliveStatus.NO_NEW_DATA;'
    'elseif counter > CounterMax'
    '    status = AliveStatus.WRONG_SEQUENCE;'
    'elseif ~ref_valid'
    '    status = AliveStatus.FIRST_MESSAGE;'
    '    prev_next = counter;'
    '    valid_next = true;'
    'else'
    '    if counter >= prev_cnt'
    '        d = counter - prev_cnt;'
    '    else'
    '        one = uint8(1);'
    '        to_max = CounterMax - prev_cnt;'
    '        d = counter + to_max;'
    '        d = d + one;'
    '    end'
    '    if d == 0'
    '        status = AliveStatus.REPEATED;'
    '    elseif d == 1'
    '        status = AliveStatus.OK;'
    '    elseif d <= MaxDelta'
    '        status = AliveStatus.OK_SOME_LOST;'
    '    else'
    '        status = AliveStatus.WRONG_SEQUENCE;'
    '    end'
    '    prev_next = counter;'
    'end'}], newline);
mfcn(b, 'alive_eval', [220 30 340 330], code, {'CounterMax','MaxDelta'}, ...
    {'status','Enum: AliveStatus'; 'prev_next','uint8'; 'valid_next','boolean'});
ud = {'SampleTime','-1','AttributesFormatString', sprintf('IC = %%<InitialCondition>\nTs = %%<SampleTime>')};
add_block('simulink/Discrete/Unit Delay', [b '/prev_cnt'], 'Position', [80 0 120 30], 'InitialCondition', '0', ud{:});
add_block('simulink/Discrete/Unit Delay', [b '/ref_valid'], 'Position', [80 0 120 30], 'InitialCondition', 'false', ud{:});
put(b, 'simulink/Sinks/Out1', 'status', 440, 0);
% sources and sink centred on the ports of alive_eval: straight lines in and out
ph = get_param([b '/alive_eval'], 'PortHandles');
pin = cell2mat(get(ph.Inport, 'Position')); pout = cell2mat(get(ph.Outport, 'Position'));
src = {'counter', 30, 14; 'rx', 30, 14; 'prev_cnt', 40, 30; 'ref_valid', 40, 30};
for k = 1:4
    p = get_param([b '/' src{k,1}], 'Position'); h = src{k,3};
    set_param([b '/' src{k,1}], 'Position', [p(1) pin(k,2) - h/2 p(1) + src{k,2} pin(k,2) + h/2]);
end
set_param([b '/status'], 'Position', [440 pout(1,2) - 7 470 pout(1,2) + 7]);
nl(b, 'counter/1', 'alive_eval/1', 'counter'); nl(b, 'rx/1', 'alive_eval/2', 'rx');
nl(b, 'alive_eval/1', 'status/1', '');
nl(b, 'prev_cnt/1', 'alive_eval/3', 'prev_cnt'); nl(b, 'ref_valid/1', 'alive_eval/4', 'ref_valid');
% feedback: right (room for the propagated label), below the block, left, up into the delay
bot = get_param([b '/alive_eval'], 'Position'); bot = bot(4);
fb = {2, 'prev_cnt', 140, 60, 40; 3, 'ref_valid', 110, 30, 25};   % upper output takes the outer loop: no crossing
for k = 1:2
    o = pout(fb{k,1}, :); dp = get_param([b '/' fb{k,2}], 'PortHandles'); di = get_param(dp.Inport, 'Position');
    xr = o(1) + fb{k,3}; yb = bot + fb{k,4}; xl = di(1) - fb{k,5};
    h = add_line(b, [o; xr o(2); xr yb; xl yb; xl di(2); di]);
    set_param(get_param(h, 'SrcPortHandle'), 'ShowPropagatedSignals', 'on');
end
note(b, 'counter (IntScal_u8), rx (boolean)', ['NO_NEW_DATA if not rx; WRONG_SEQUENCE if counter > CounterMax; ' ...
    'FIRST_MESSAGE for the first message; else d = (counter - prev_cnt) mod (CounterMax + 1): 0 REPEATED, 1 OK, ' ...
    '<= MaxDelta OK_SOME_LOST, else WRONG_SEQUENCE. prev_cnt / ref_valid = reference of the previous step.'], 'status (AliveStatus)');
end

function mfcn(b, name, pos, code, prm, outs)
% MATLAB Function block: prm = names of mask parameters (non-tunable), outs = {name, type}
blk = [b '/' name];
add_block('simulink/User-Defined Functions/MATLAB Function', blk, 'Position', pos);
ch = sfroot().find('-isa','Stateflow.EMChart','Path', blk);
ch.Script = code; ch.SaturateOnIntegerOverflow = false;
set_param(blk, 'Description', regexp(code, '(?<=% Overview\n%   )[^\n]+', 'match', 'once'));
for k = 1:numel(prm), d = ch.find('-isa','Stateflow.Data','Name',prm{k}); d.Scope = 'Parameter'; d.Tunable = false; end
for k = 1:size(outs,1), d = ch.find('-isa','Stateflow.Data','Name',outs{k,1}); d.DataType = outs{k,2}; end
end

function put(b, src, name, x, y, varargin)
h = 30; w = 50; if contains(src, {'In1','Out1'}), h = 14; w = 30; end
add_block(src, [b '/' name], 'Position', [x y - h/2 x + w y + h/2], varargin{:});
end

function nl(b, src, dst, name)
% lines from an Inport or a MATLAB Function (chart) show the propagated name ('' = branch or
% chart output, no own label); others get a label
h = add_line(b, src, dst, 'autorouting', 'on');
sb = get_param(h,'SrcBlockHandle'); bt = get_param(sb,'BlockType');
if strcmp(bt, 'Inport') || (strcmp(bt, 'SubSystem') && strcmp(get_param(sb,'SFBlockType'), 'MATLAB Function'))
    set_param(get_param(h,'SrcPortHandle'), 'ShowPropagatedSignals', 'on');
elseif ~isempty(name)
    set_param(h, 'Name', name);
end
end

function note(b, in, d, out)
% MAB jc_0603: tags in the order Input:/Description:/Output:
a = Simulink.Annotation([b '/description']); a.Text = sprintf('Input: %s\nDescription: %s\nOutput: %s', in, d, out);
a.HorizontalAlignment = 'left'; a.Position = [20 -80 460 -40];
end
