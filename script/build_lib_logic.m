%BUILD_LIB_LOGIC Rebuild the contents of the lib_logic blocks (masks are kept).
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
set_param(L,'Lock','on'); save_system(L);
fprintf('%s: contents of %d blocks rebuilt\n', L, size(E,1)+1);

function addop(path, pos, op)
add_block('simulink/Logic and Bit Operations/Logical Operator', path, 'Position',pos, 'Operator',op);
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
