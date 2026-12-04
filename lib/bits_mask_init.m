function [ttl, pl_in, pl_out] = bits_mask_init(blk, kind, a, b)
%BITS_MASK_INIT Shared mask initialization of the lib_bits blocks.
%   kind 'pack' / 'unpack': a = word length ('8'|'16'|'32'), b = number of bits N.
%   kind 'join' / 'split':  a = format, e.g. '4 x u8 -> u32' / 'u32 -> 4 x u8'.
%   Part k (k = 0..n-1) is bits k*w .. k*w+w-1 of the word (part 0 = least significant).
%   Rebuilds the block contents when the port configuration changes (not in a locked
%   library) and returns the icon title and port labels.
switch kind
    case {'pack','unpack'}
        wl = str2double(a); n = double(b); w = 1;
        if ~(isscalar(n) && n == round(n) && n >= 1 && n <= wl)
            error('lib_bits:NumBits','%s: number of bits must be an integer 1..%d (got %s).', blk, wl, mat2str(b));
        end
    case 'join'
        t = regexp(a,'(\d+) x u(\d+) -> u(\d+)','tokens','once'); t = str2double(t);
        n = t(1); w = t(2); wl = t(3);
    case 'split'
        t = regexp(a,'u(\d+) -> (\d+) x u(\d+)','tokens','once'); t = str2double(t);
        wl = t(1); n = t(2); w = t(3);
end
pack = any(strcmp(kind,{'pack','join'}));
if w == 1, pt = 'boolean'; pfx = 'bit'; elseif w == 8, pt = 'IntScal_u8'; pfx = 'byte'; else, pt = 'IntScal_u16'; pfx = 'word'; end
wt = sprintf('IntScal_u%d', wl);
parts = arrayfun(@(k) sprintf('%s%d', pfx, k), 0:n-1, 'UniformOutput', false);
if pack, pl_in = parts; pl_out = {'y'}; ttl = sprintf('%s\n-> u%d', ifc(w == 1, sprintf('%d bits', n), sprintf('%d x u%d', n, w)), wl);
else,    pl_in = {'u'}; pl_out = parts; ttl = sprintf('u%d ->\n%s', wl, ifc(w == 1, sprintf('%d bits', n), sprintf('%d x u%d', n, w))); end

bd = bdroot(blk);
if strcmp(get_param(bd,'BlockDiagramType'),'library') && strcmp(get_param(bd,'Lock'),'on'), return; end
% rebuild only when the contents differ from the configuration. Compare the contents, not a
% stored flag: a library link gets the library's contents back when the model is loaded.
if isappdata(0,'bits_mask_init_busy'), return; end      % adding ports redraws the icon,
                                                         % which re-enters this function
want = sprintf('%s|%s|%s|u32', strjoin(ifc(pack, parts, {'u'}), ','), ifc(pack, pt, wt), mat2str((0:n-1)*w));
if ~pack, want = sprintf('%s|%d', want, n); end
if strcmp(current(blk, pack), want), return; end
setappdata(0,'bits_mask_init_busy',true); c = onCleanup(@() rmappdata(0,'bits_mask_init_busy'));
build(blk, pack, wl, n, w, pt, wt, parts);
end

function s = current(blk, pack)
% the same signature, read from the block contents ('' if incomplete)
f = {'LookUnderMasks','all','FollowLinks','on','SearchDepth',1};
ip = find_system(blk, f{:}, 'BlockType','Inport'); s = '';
if isempty(ip) || getSimulinkBlockHandle([blk '/shift']) < 0, return; end
[~, o] = sort(str2double(get_param(ip,'Port'))); ip = ip(o);
nm = cellfun(@(p) get_param(p,'Name'), ip, 'UniformOutput', false);
s = sprintf('%s|%s|%s', strjoin(nm', ','), get_param(ip{1},'OutDataTypeStr'), get_param([blk '/shift'],'BitShiftNumber'));
% shifts in u32 (MISRA: a u8/u16 shift is promoted to signed int and generated as multiply / asr)
if getSimulinkBlockHandle([blk '/widen']) > 0 && strcmp(get_param([blk '/widen'],'OutDataTypeStr'),'IntScal_u32'), s = [s '|u32']; end
if ~pack   % unpack: the part type is on the narrow block, the outputs must match the parts
    s = sprintf('%s|%d', s, numel(find_system(blk, f{:}, 'BlockType','Outport')));
end
end

function build(blk, pack, wl, n, w, pt, wt, parts)
% MAB layout: ports left/right, parts 30 px apart and aligned with the Mux/Demux ports
delete_line(find_system(blk,'LookUnderMasks','all','FollowLinks','on','SearchDepth',1,'FindAll','on','Type','line'));
c = find_system(blk,'LookUnderMasks','all','FollowLinks','on','SearchDepth',1,'Type','Block'); delete_block(c(2:end));
a = find_system(blk,'LookUnderMasks','all','FollowLinks','on','SearchDepth',1,'FindAll','on','Type','annotation');
for k = 1:numel(a), delete(get_param(a(k),'Object')); end
yc = 30 + 15*n;                                          % centre of the Mux/Demux
sh = mat2str((0:n-1)*w);
if pack
    for k = 1:n
        y = 15 + 30*k;
        add_block('simulink/Sources/In1',[blk '/' parts{k}],'Position',[20 y-7 50 y+7],'OutDataTypeStr',pt);
    end
    add_block('simulink/Signal Routing/Mux',[blk '/parts'],'Inputs',num2str(n),'DisplayOption','bar', ...
        'Position',[120 30 125 30+30*n]);
    add_block('simulink/Signal Attributes/Data Type Conversion',[blk '/widen'],'OutDataTypeStr','IntScal_u32', ...
        'Position',[170 yc-15 230 yc+15]);
    add_block('simulink/Logic and Bit Operations/Shift Arithmetic',[blk '/shift'],'BitShiftNumberSource','Dialog', ...
        'BitShiftDirection','Left','BitShiftNumber',sh,'Position',[280 yc-15 340 yc+15]);
    add_block('simulink/Logic and Bit Operations/Bitwise Operator',[blk '/or_parts'],'logicop','OR', ...
        'UseBitMask','off','NumInputPorts','1','Position',[410 yc-15 450 yc+15]);
    add_block('simulink/Sinks/Out1',[blk '/y'],'Position',[610 yc-7 640 yc+7]);
    for k = 1:n, nl(blk,[parts{k} '/1'],sprintf('parts/%d',k),parts{k}); end
    nl(blk,'parts/1','widen/1','parts'); nl(blk,'widen/1','shift/1','parts_wide');
    nl(blk,'shift/1','or_parts/1','shifted');
    if wl < 32
        add_block('simulink/Signal Attributes/Data Type Conversion',[blk '/narrow'],'OutDataTypeStr',wt, ...
            'Position',[500 yc-15 560 yc+15]);
        nl(blk,'or_parts/1','narrow/1','y_wide'); nl(blk,'narrow/1','y/1','y');
    else
        nl(blk,'or_parts/1','y/1','y');
    end
else
    add_block('simulink/Sources/In1',[blk '/u'],'Position',[20 yc-7 50 yc+7],'OutDataTypeStr',wt);
    add_block('simulink/Signal Attributes/Data Type Conversion',[blk '/widen'],'OutDataTypeStr','IntScal_u32', ...
        'Position',[60 yc-15 90 yc+15]);
    add_block('simulink/Logic and Bit Operations/Shift Arithmetic',[blk '/shift'],'BitShiftNumberSource','Dialog', ...
        'BitShiftDirection','Right','BitShiftNumber',sh,'Position',[100 yc-15 160 yc+15]);
    add_block('simulink/Logic and Bit Operations/Bitwise Operator',[blk '/mask'],'logicop','AND', ...
        'UseBitMask','on','BitMask',num2str(2^w - 1),'Position',[210 yc-15 260 yc+15]);
    add_block('simulink/Signal Attributes/Data Type Conversion',[blk '/narrow'],'OutDataTypeStr',pt, ...
        'Position',[310 yc-15 370 yc+15]);
    add_block('simulink/Signal Routing/Demux',[blk '/parts'],'Outputs',num2str(n),'DisplayOption','bar', ...
        'Position',[420 30 425 30+30*n]);
    for k = 1:n
        y = 15 + 30*k;
        add_block('simulink/Sinks/Out1',[blk '/' parts{k}],'Position',[490 y-7 520 y+7]);
    end
    set_param([blk '/parts'],'AttributesFormatString','%<DisplayOption>, bus: %<BusSelectionMode>');
    nl(blk,'u/1','widen/1','u'); nl(blk,'widen/1','shift/1','u_wide'); nl(blk,'shift/1','mask/1','u_shifted');
    nl(blk,'mask/1','narrow/1','parts_wide'); nl(blk,'narrow/1','parts/1','parts');
    for k = 1:n, nl(blk,sprintf('parts/%d',k),[parts{k} '/1'],parts{k}); end
end
note(blk, pack, wl, n, w, pt, wt, parts);
pos = get_param(blk,'Position');                        % block height follows the port count
set_param(blk,'Position',[pos(1:3) pos(2) + max(60, 15*n + 10)]);
% MAB db_0140: show the conversion parameters
dtc = find_system(blk,'LookUnderMasks','all','FollowLinks','on','SearchDepth',1,'BlockType','DataTypeConversion');
for k = 1:numel(dtc)
    set_param(dtc{k},'AttributesFormatString', sprintf('%%<RndMeth>, %%<ConvertRealWorld>\nlock: %%<LockScale>, Ts = %%<SampleTime>'));
end
end

function note(blk, pack, wl, n, w, pt, wt, parts)
% MAB jc_0603: layer description annotation, tags in the order Input:/Description:/Output:
if pack
    io = {sprintf('%s .. %s (%s)', parts{1}, parts{end}, pt), sprintf('y (%s)', wt)};
    d = sprintf('y = OR of part_k << %d*k, k = 0..%d (part 0 = least significant), computed in u32.', w, n-1);
else
    io = {sprintf('u (%s)', wt), sprintf('%s .. %s (%s)', parts{1}, parts{end}, pt)};
    d = sprintf('part_k = (u >> %d*k) AND %d, k = 0..%d (part 0 = least significant), computed in u32.', w, 2^w-1, n-1);
end
if wl == n*w, d = [d ' All bits used.'];
elseif pack, d = sprintf('%s Bits %d..%d are 0.', d, n*w, wl-1);
else, d = sprintf('%s Bits %d..%d are ignored.', d, n*w, wl-1); end
a = Simulink.Annotation([blk '/description']);
a.Text = sprintf('Input: %s\nDescription: %s\nOutput: %s', io{1}, d, io{2});
a.HorizontalAlignment = 'left'; a.Position = [20 -70 520 -20];
end

function nl(b, src, dst, name)
% lines from an Inport or Mux/Demux port show the propagated name; others get a label
h = add_line(b, src, dst, 'autorouting','on');
if isempty(name), return; end
if strcmp(get_param(get_param(h,'SrcBlockHandle'),'BlockType'),'Inport')
    set_param(get_param(h,'SrcPortHandle'),'ShowPropagatedSignals','on');
else
    set_param(h,'Name',name);
end
end

function y = ifc(c, a, b)
if c, y = a; else, y = b; end
end
