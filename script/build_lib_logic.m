%BUILD_LIB_LOGIC Rebuild the contents of the lib_logic blocks (masks kept; Hysteresis,
% FaultCounter and Toggle are recreated with their masks).
% Layout follows MAB: ports left/right, orthogonal named lines, descriptive block names,
% Unit Delay ICs shown, a Description on every block. Re-run after changing a block.
proj = currentProject; L = 'lib_logic';
load_system(L); set_param(L,'Lock','off');
ud = {'InitialCondition','IC','SampleTime','-1','AttributesFormatString',sprintf('IC = %%<InitialCondition>\nTs = %%<SampleTime>')};

% ---- edge detectors: y = f(u, u(k-1))
E = { % block         operator block   extra NOT on      description
    'RisingEdge',  'rise',   'AND', 'prev', 'y = u AND NOT u(k-1): true for one step when u goes false -> true. IC = u before the first step.'
    'FallingEdge', 'fall',   'AND', 'u',    'y = NOT u AND u(k-1): true for one step when u goes true -> false. IC = u before the first step.'
    'Edge',        'change', 'XOR', '',     'y = u XOR u(k-1): true for one step when u changes. IC = u before the first step.'};
for i = 1:size(E,1)
    [nm, op, opType, notOn, desc] = E{i,:}; b = [L '/' nm]; clear_contents(b);
    add_block('simulink/Sources/In1',[b '/u'],'Position',[30 53 60 67],'OutDataTypeStr','boolean');
    add_block('simulink/Discrete/Unit Delay',[b '/prev'],'Position',[110 75 150 105],ud{:});
    addop([b '/' op], [290 45 320 105], opType);
    add_block('simulink/Sinks/Out1',[b '/y'],'Position',[400 68 430 82]);
    nl(b,'u/1','prev/1','u');
    switch notOn
        case 'prev'
            addop([b '/not_prev'], [200 75 230 105], 'NOT');
            nl(b,'u/1',[op '/1'],''); nl(b,'prev/1','not_prev/1','u_prev'); nl(b,'not_prev/1',[op '/2'],'not_u_prev');
        case 'u'
            addop([b '/not_u'], [200 45 230 75], 'NOT');
            nl(b,'u/1','not_u/1',''); nl(b,'not_u/1',[op '/1'],'not_u'); nl(b,'prev/1',[op '/2'],'u_prev');
        otherwise
            nl(b,'u/1',[op '/1'],''); nl(b,'prev/1',[op '/2'],'u_prev');
    end
    nl(b,[op '/1'],'y/1','y'); set_param(b,'Description',desc);
    note(b, desc, 'u (boolean)', 'y (boolean)');
end

% ---- SR latch: Q = (S AND (D OR NOT R)) OR (Q(k-1) AND NOT R), D = 1 for set dominant
b = [L '/SRLatch']; clear_contents(b);
add_block('simulink/Sources/In1',[b '/S'],'Position',[30 53 60 67],'OutDataTypeStr','boolean');
add_block('simulink/Sources/In1',[b '/R'],'Position',[30 153 60 167],'OutDataTypeStr','boolean','Port','2');
add_block('simulink/Sources/Constant',[b '/D'],'Position',[90 70 150 90],'Value','D_set','OutDataTypeStr','boolean');
addop([b '/not_R'], [110 145 140 175], 'NOT');
addop([b '/D_or_notR'], [200 70 230 110], 'OR');
addop([b '/set_path'], [290 45 320 105], 'AND');
add_block('simulink/Discrete/Unit Delay',[b '/Q_prev'],'Position',[200 175 240 205],ud{:});
addop([b '/hold_path'], [290 145 320 205], 'AND');
addop([b '/or_Q'], [380 25 410 225], 'OR');
addop([b '/not_Q'], [500 245 530 275], 'NOT');
add_block('simulink/Sinks/Out1',[b '/Q'],'Position',[590 118 620 132]);
add_block('simulink/Sinks/Terminator',[b '/Q_not'],'Position',[590 250 610 270]);   % mask init: Outport if shown
nl(b,'S/1','set_path/1','S'); nl(b,'R/1','not_R/1','R');
nl(b,'D/1','D_or_notR/1','D'); nl(b,'not_R/1','hold_path/1','not_R'); nl(b,'not_R/1','D_or_notR/2','');
nl(b,'D_or_notR/1','set_path/2','set_ok'); nl(b,'Q_prev/1','hold_path/2','Q_prev');
nl(b,'set_path/1','or_Q/1','set_Q'); nl(b,'hold_path/1','or_Q/2','hold_Q');
p1 = pp([b '/or_Q'],'Outport',1); p2 = pp([b '/Q_prev'],'Inport',1);   % feedback along the bottom
nl(b,'or_Q/1','Q/1','Q'); nl(b,'not_Q/1','Q_not/1','Q_not');
q = pp([b '/not_Q'],'Inport',1);                % branches after the "Q" label (MAB jc_0903)
add_line(b, [p1(1)+40 p1(2); p1(1)+40 300; 175 300; 175 p2(2); p2]);   % feedback along the bottom
add_line(b, [p1(1)+60 p1(2); p1(1)+60 q(2); q]);
set_param(b,'Description',['Q = (S AND (D OR NOT R)) OR (Q(k-1) AND NOT R); D = 1 set dominant, 0 reset ' ...
    'dominant. IC = initial Q. Q_not = NOT Q (optional output).']);
note(b, get_param(b,'Description'), 'S, R (boolean)', 'Q (boolean), Q_not = NOT Q (boolean, optional)');
m = Simulink.Mask.get(b);                   % re-added Q_not line: routed and named like the others
m.Initialization = strrep(m.Initialization, "add_line(blk,'not_Q/1','Q_not/1');", ...
    "set_param(add_line(blk,'not_Q/1','Q_not/1','autorouting','on'),'Name','Q_not');");
% ---- Hysteresis, FaultCounter, Toggle: masks are created here too (blocks recreated)
pos = {'Hysteresis' [50 180 150 240]; 'FaultCounter' [200 180 320 240]; 'Toggle' [370 172 470 248]};
for k = 1:size(pos,1)
    b = [L '/' pos{k,1}]; if getSimulinkBlockHandle(b) > 0, delete_block(b); end
end
ic01 = 'if ~(isscalar(IC) && any(IC == [0 1])), error(''lib_logic:IC'', ''%s: IC must be 0 or 1.'', gcb); end';

% Hysteresis: y = (u > On) OR (y(k-1) AND u >= Off)
b = [L '/Hysteresis'];
d = ['Two-point switch with hysteresis: y = (u > On) OR (y(k-1) AND u >= Off). y switches on above On, ' ...
    'off below Off, holds in between. u any integer / fixed-point type (On, Off are converted to it); IC = initial y.'];
add_masked_block(b, pos{1,2}, d, {'On','edit','Switch-on threshold On (y = 1 when u > On)','1',[]; ...
    'Off','edit','Switch-off threshold Off <= On (y = 0 when u < Off)','0',[]; 'IC','edit','Initial y (0 or 1)','0',[]}, ...
    sprintf(['if ~(isscalar(On) && isscalar(Off) && Off <= On), error(''lib_logic:Hysteresis'', ' ...
    '''%%s: needs scalar thresholds with Off <= On.'', gcb); end\n%s'], ic01), ...
    sprintf(['plot([0.15 0.6 0.6 0.85],[0.25 0.25 0.75 0.75]); plot([0.85 0.4 0.4 0.15],[0.75 0.75 0.25 0.25]);\n' ...
    'text(0.5,0.08,sprintf(''\\\\fontsize{7}off %%g / on %%g'', Off, On),''horizontalAlignment'',''center'',''texmode'',''on'');']), 'off');
clear_contents(b);
add_block('simulink/Sources/In1',[b '/u'],'Position',[30 78 60 92]);
cmp(b, 'above_on', [140 30 200 60], '>', 'On'); cmp(b, 'above_off', [140 100 200 130], '>=', 'Off');
add_block('simulink/Discrete/Unit Delay',[b '/y_prev'],'Position',[140 170 180 200],ud{:});
addop([b '/hold'], [260 110 290 190], 'AND'); addop([b '/set_or_hold'], [350 35 380 165], 'OR');
add_block('simulink/Sinks/Out1',[b '/y'],'Position',[460 93 490 107]);
nl(b,'u/1','above_on/1','u'); nl(b,'u/1','above_off/1','');
nl(b,'above_on/1','set_or_hold/1','above_on'); nl(b,'above_off/1','hold/1','above_off');
nl(b,'y_prev/1','hold/2','y_prev'); nl(b,'hold/1','set_or_hold/2','hold_y');
nl(b,'set_or_hold/1','y/1','y'); nl(b,'set_or_hold/1','y_prev/1','');
note(b, d, 'u (integer / fixed point)', 'y (boolean)');

% FaultCounter: cnt += Inc on fault (saturates at Max), -= Dec otherwise (saturates at 0);
% Failed = SR latch: set at cnt >= Max, reset at cnt <= Heal
b = [L '/FaultCounter'];
d = ['Fault qualification counter: fault true: cnt = min(cnt(k-1) + Inc, Max); false: cnt = cnt(k-1) - min(cnt(k-1), Dec). ' ...
    'Failed = (cnt >= Max) OR (Failed(k-1) AND NOT (cnt <= Heal)): confirmed at Max, healed at Heal. ' ...
    'Starts at cnt = 0, Failed = 0. cnt IntScal_u16 (sums in u32: no overflow).'];
add_masked_block(b, pos{2,2}, d, {'Inc','edit','Increment per fault step Inc','1',[]; ...
    'Dec','edit','Decrement per fault-free step Dec','1',[]; 'Max','edit','Failed threshold = upper limit Max (<= 65535)','10',[]; ...
    'Heal','edit','Healed threshold Heal (0 .. Max-1)','0',[]}, ...
    sprintf(['isint = @(v, lo, hi) isscalar(v) && v == round(v) && v >= lo && v <= hi;\n' ...
    'if ~(isint(Inc,1,65535) && isint(Dec,1,65535) && isint(Max,1,65535) && isint(Heal,0,Max-1))\n' ...
    '    error(''lib_logic:FaultCounter'', ''%%s: Inc, Dec, Max integers 1 .. 65535, Heal integer 0 .. Max-1.'', gcb); end']), ...
    sprintf(['port_label(''input'',1,''fault''); port_label(''output'',1,''Failed''); port_label(''output'',2,''cnt'');\n' ...
    'disp(sprintf(''+%%d / -%%d\\n%%d .. %%d'', Inc, Dec, Heal, Max));']), 'off');
clear_contents(b);
add_block('simulink/Sources/In1',[b '/fault'],'Position',[30 223 60 237],'OutDataTypeStr','boolean');
add_block('simulink/Discrete/Unit Delay',[b '/cnt_prev'],'Position',[60 95 100 125], ...
    'InitialCondition','0','SampleTime','-1','AttributesFormatString',ud{6});
cst(b, 'inc', [140 45 190 65], 'Inc', 'IntScal_u32');
add_block('simulink/Math Operations/Sum',[b '/add_inc'],'Position',[240 40 270 100],'Inputs','++', ...
    'AccumDataTypeStr','IntScal_u32','OutDataTypeStr','IntScal_u32');
cst(b, 'max_cnt', [240 125 290 145], 'Max', 'IntScal_u32');
mm(b, 'limit_max', [340 60 370 120]);
add_block('simulink/Signal Attributes/Data Type Conversion',[b '/cnt_up'],'Position',[410 75 470 105], ...
    'OutDataTypeStr','IntScal_u16','RndMeth','Floor');
cst(b, 'dec', [140 175 190 195], 'Dec', 'IntScal_u16');
mm(b, 'limit_dec', [240 165 270 205]);
add_block('simulink/Math Operations/Sum',[b '/sub_dec'],'Position',[340 145 370 205],'Inputs','+-', ...
    'AccumDataTypeStr','IntScal_u32','OutDataTypeStr','IntScal_u16');
add_block('simulink/Signal Routing/Switch',[b '/select'],'Position',[530 70 580 230],'Criteria','u2 ~= 0', ...
    'AttributesFormatString',sw_fmt());
cmp(b, 'at_max', [650 210 710 240], '>=', 'Max'); cmp(b, 'at_heal', [650 280 710 310], '<=', 'Heal');
addop([b '/not_healed'], [760 280 790 310], 'NOT');
add_block('simulink/Discrete/Unit Delay',[b '/Failed_prev'],'Position',[760 340 800 370], ...
    'InitialCondition','0','SampleTime','-1','AttributesFormatString',ud{6});
addop([b '/hold_failed'], [850 285 880 365], 'AND'); addop([b '/confirm'], [930 215 960 305], 'OR');
add_block('simulink/Sinks/Out1',[b '/Failed'],'Position',[1030 253 1060 267]);
add_block('simulink/Sinks/Out1',[b '/cnt'],'Position',[1030 143 1060 157],'Port','2');
nl(b,'cnt_prev/1','add_inc/1','cnt_prev'); nl(b,'inc/1','add_inc/2','Inc');
nl(b,'add_inc/1','limit_max/1','cnt_inc'); nl(b,'max_cnt/1','limit_max/2','Max');
nl(b,'limit_max/1','cnt_up/1','cnt_sat'); nl(b,'cnt_up/1','select/1','cnt_up');
nl(b,'cnt_prev/1','limit_dec/1',''); nl(b,'dec/1','limit_dec/2','Dec');
nl(b,'cnt_prev/1','sub_dec/1',''); nl(b,'limit_dec/1','sub_dec/2','dec_step');
nl(b,'sub_dec/1','select/3','cnt_down'); nl(b,'fault/1','select/2','fault');
nl(b,'select/1','cnt/1','cnt'); nl(b,'select/1','cnt_prev/1',''); nl(b,'select/1','at_max/1',''); nl(b,'select/1','at_heal/1','');
nl(b,'at_max/1','confirm/1','at_max'); nl(b,'at_heal/1','not_healed/1','at_heal');
nl(b,'not_healed/1','hold_failed/1','not_healed'); nl(b,'Failed_prev/1','hold_failed/2','Failed_prev');
nl(b,'hold_failed/1','confirm/2','hold_failed'); nl(b,'confirm/1','Failed/1','Failed'); nl(b,'confirm/1','Failed_prev/1','');
note(b, d, 'fault (boolean)', 'Failed (boolean), cnt (IntScal_u16)');

% Toggle: Q = (Q(k-1) XOR (T AND NOT T(k-1))) AND NOT R
b = [L '/Toggle'];
d = ['Toggle (T flip-flop): Q = (Q(k-1) XOR rise) AND NOT R, rise = T AND NOT T(k-1): Q flips on each rising ' ...
    'edge of T; R resets Q (R wins). T(k-1) = 0 before the first step (T true at start toggles); IC = initial Q.'];
add_masked_block(b, pos{3,2}, d, {'IC','edit','Initial Q (0 or 1)','0',[]}, ic01, ...
    sprintf(['port_label(''input'',1,''T''); port_label(''input'',2,''R''); port_label(''output'',1,''Q'');\n' ...
    'text(0.5,0.55,''\\fontsize{14}\\bfT'',''horizontalAlignment'',''center'',''verticalAlignment'',''middle'',''texmode'',''on'');\n' ...
    'text(0.5,0.1,''\\fontsize{7}toggle'',''horizontalAlignment'',''center'',''verticalAlignment'',''middle'',''texmode'',''on'');']), 'off');
clear_contents(b);
add_block('simulink/Sources/In1',[b '/T'],'Position',[30 53 60 67],'OutDataTypeStr','boolean');
add_block('simulink/Sources/In1',[b '/R'],'Position',[30 233 60 247],'OutDataTypeStr','boolean','Port','2');
add_block('simulink/Discrete/Unit Delay',[b '/T_prev'],'Position',[110 85 150 115], ...
    'InitialCondition','0','SampleTime','-1','AttributesFormatString',ud{6});
addop([b '/not_T_prev'], [200 85 230 115], 'NOT'); addop([b '/rise'], [280 45 310 105], 'AND');
add_block('simulink/Discrete/Unit Delay',[b '/Q_prev'],'Position',[280 145 320 175],ud{:});
addop([b '/flip'], [370 60 400 160], 'XOR'); addop([b '/not_R'], [370 225 400 255], 'NOT');
addop([b '/apply_R'], [460 100 490 240], 'AND');
add_block('simulink/Sinks/Out1',[b '/Q'],'Position',[560 163 590 177]);
nl(b,'T/1','rise/1','T'); nl(b,'T/1','T_prev/1',''); nl(b,'T_prev/1','not_T_prev/1','T_prev');
nl(b,'not_T_prev/1','rise/2','not_T_prev'); nl(b,'rise/1','flip/1','rise'); nl(b,'Q_prev/1','flip/2','Q_prev');
nl(b,'R/1','not_R/1','R'); nl(b,'flip/1','apply_R/1','flipped'); nl(b,'not_R/1','apply_R/2','not_R');
nl(b,'apply_R/1','Q/1','Q'); nl(b,'apply_R/1','Q_prev/1','');
note(b, d, 'T, R (boolean)', 'Q (boolean)');

set_param(L,'Lock','on'); save_system(L);
fprintf('%s: contents of %d blocks rebuilt\n', L, size(E,1)+1+size(pos,1));

function addop(path, pos, op)
add_block('simulink/Logic and Bit Operations/Logical Operator', path, 'Position',pos, 'Operator',op);
end

function cmp(b, name, pos, op, c)
add_block('simulink/Logic and Bit Operations/Compare To Constant',[b '/' name],'Position',pos, ...
    'relop',op,'const',c,'OutDataTypeStr','boolean');
end

function cst(b, name, pos, v, t)
add_block('simulink/Sources/Constant',[b '/' name],'Position',pos,'Value',v,'OutDataTypeStr',t);
end

function mm(b, name, pos)
add_block('simulink/Math Operations/MinMax',[b '/' name],'Position',pos,'Function','min','Inputs','2');
end

function s = sw_fmt()
% Switch parameters MAB db_0140 wants displayed (as lib/field_mask_init.m)
s = sprintf('%%<Criteria>, threshold %%<Threshold>\nsame DT: %%<InputSameDT>, lock: %%<LockScale>\n%%<RndMeth>, ZC: %%<ZeroCross>, Ts = %%<SampleTime>');
end

function p = pp(blk, kind, k)
ph = get_param(blk,'PortHandles'); p = get_param(ph.(kind)(k),'Position');
end

function clear_contents(b)
delete_line(find_system(b,'LookUnderMasks','all','SearchDepth',1,'FindAll','on','Type','line'));
c = find_system(b,'LookUnderMasks','all','SearchDepth',1,'Type','Block'); delete_block(c(2:end));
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

function note(b, desc, in, out)
% MAB jc_0603: layer description annotation, tags in the order Input:/Description:/Output:
old = find_system(b,'LookUnderMasks','all','SearchDepth',1,'FindAll','on','Type','annotation');
for k = 1:numel(old), delete(get_param(old(k),'Object')); end
w = @(tag, s) strjoin(textwrap({[tag ' ' s]}, 80), newline);
txt = strjoin({w('Input:',in), w('Description:',desc), w('Output:',out)}, newline);   % order of the check's tags
a = Simulink.Annotation([b '/description']); a.Text = txt; a.HorizontalAlignment = 'left';
n = numel(strsplit(txt, newline)); a.Position = [20 -20-14*n 520 -20];
end
