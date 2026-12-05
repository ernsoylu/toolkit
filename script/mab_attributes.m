function mab_attributes(sys, spread, sc, gotos)
%MAB_ATTRIBUTES MAB finish of a library: block settings, parameter display and layout.
%   mab_attributes(L) runs over all blocks inside L (masks included) and sets:
%   - AttributesFormatString so that every parameter the MAB db_0140 check lists for the block
%     type is shown (empty strings get the standard format below, as in build_lib_math; custom
%     ones keep their text and get the missing parameters appended);
%   - Saturate on integer overflow on every block that converts data types (DTC, Sum, Product,
%     MinMax, Abs, Switch ...) and rounding method Simplest on every block that has one;
%   - Logical Operator / Relational Operator: inputs of the same data type required.
%   mab_attributes(L, blks, [fx fy]) first finishes the hand layout of the subsystems blks
%   (MAB jc_0903: no crossing lines, no text over lines):
%   - lines that run backwards (feedback into a Unit Delay ...) become Goto / From pairs (local
%     scope, tag = signal name, block names hidden: the icon shows the tag); forward branches stay
%     lines. gotos = {blk, 'src/port', 'dst/port'; ...} forces a branch through Goto / From where
%     it would cross other lines;
%   - block centres scaled by [fx fy] (sizes kept, so port order and alignment stay), every line
%     re-routed (Simulink.BlockDiagram.routeLine), the description annotation put back above the
%     blocks: room for the parameter text below each block.
%   Call it in a library builder after the contents are built, before locking and saving.
std = struct( ...
    'Constant', '%<OutDataTypeStr>, 1-D: %<VectorParams1D>\n%<SamplingMode>, lock: %<LockScale>\nTs = %<SampleTime>, frame %<FramePeriod>', ...
    'DataTypeConversion', '%<RndMeth>, %<ConvertRealWorld>\nlock: %<LockScale>, Ts = %<SampleTime>', ...
    'MinMax', '%<Function>, same DT: %<InputSameDT>\nlock: %<LockScale>, %<RndMeth>\nZC: %<ZeroCross>, Ts = %<SampleTime>', ...
    'Sum', 'acc %<AccumDataTypeStr>, same DT: %<InputSameDT>\n%<CollapseMode> %<CollapseDim>, lock: %<LockScale>\n%<RndMeth>, Ts = %<SampleTime>', ...
    'Abs', 'ZC: %<ZeroCross>, lock: %<LockScale>\n%<RndMeth>, Ts = %<SampleTime>', ...
    'Switch', '%<Criteria>, threshold %<Threshold>\nsame DT: %<InputSameDT>, lock: %<LockScale>\n%<RndMeth>, ZC: %<ZeroCross>, Ts = %<SampleTime>', ...
    'UnitDelay', 'IC = %<InitialCondition>\nTs = %<SampleTime>', ...
    'Delay', 'IC = %<InitialCondition>\nTs = %<SampleTime>');
need = struct('Constant', {{'VectorParams1D','SamplingMode','LockScale','SampleTime','FramePeriod'}}, ...
    'DataTypeConversion', {{'LockScale','ConvertRealWorld','RndMeth','SampleTime'}}, ...
    'MinMax', {{'InputSameDT','LockScale','RndMeth','ZeroCross','SampleTime'}}, ...
    'Sum', {{'CollapseMode','CollapseDim','InputSameDT','AccumDataTypeStr','LockScale','RndMeth','SampleTime'}}, ...
    'Abs', {{'ZeroCross','SampleTime','LockScale','RndMeth'}}, ...
    'Switch', {{'Threshold','InputSameDT','LockScale','RndMeth','ZeroCross','SampleTime'}}, ...
    'UnitDelay', {{'InitialCondition','SampleTime'}}, 'Delay', {{'InitialCondition','SampleTime'}});
if nargin > 1
    for k = 1:numel(spread)
        frc = {}; if nargin > 3, frc = gotos(strcmp(gotos(:,1), get_param(spread{k}, 'Name')), 2:3); end
        backward_to_goto(spread{k}, frc);
        bl = setdiff(find_system(spread{k}, 'LookUnderMasks','all', 'SearchDepth',1, 'Type','block'), spread(k));
        for j = 1:numel(bl)
            q = get_param(bl{j}, 'Position'); c = (q(1:2) + q(3:4)) / 2; h = (q(3:4) - q(1:2)) / 2;
            c = round(c .* sc); set_param(bl{j}, 'Position', [c - h, c + h]);
        end
        place_goto_from(spread{k}, bl);
        p = cell2mat(get_param(bl, 'Position'));
        Simulink.BlockDiagram.routeLine(find_system(spread{k}, 'LookUnderMasks','all', 'SearchDepth',1, 'FindAll','on', 'Type','line'));
        an = find_system(spread{k}, 'LookUnderMasks','all', 'SearchDepth',1, 'FindAll','on', 'Type','annotation');
        for j = 1:numel(an)
            a = get_param(an(j), 'Object'); hh = a.Position(4) - a.Position(2);
            a.Position = [min(p(:,1)) min(p(:,2))-30-hh min(p(:,1))+520 min(p(:,2))-30];
        end
    end
end
blks = find_system(sys, 'LookUnderMasks','all', 'FollowLinks','off', 'Type','block');
for k = 1:numel(blks)
    bt = get_param(blks{k}, 'BlockType'); dp = get_param(blks{k}, 'DialogParameters');
    if isstruct(dp) && isfield(dp, 'SaturateOnIntegerOverflow'), set_param(blks{k}, 'SaturateOnIntegerOverflow', 'on'); end
    if isstruct(dp) && isfield(dp, 'RndMeth'), set_param(blks{k}, 'RndMeth', 'Simplest'); end
    switch bt                                   % logical / relational: all inputs the same type
        case 'Logic', set_param(blks{k}, 'AllPortsSameDT', 'on');
        case 'RelationalOperator', set_param(blks{k}, 'InputSameDT', 'on');
    end
    if ~isfield(need, bt), continue; end
    f = get_param(blks{k}, 'AttributesFormatString');
    if isempty(f), f = strrep(std.(bt), '\n', newline); end   % no sprintf: it eats %<...>
    miss = need.(bt)(~cellfun(@(p) contains(f, ['%<' p '>']), need.(bt)));
    if ~isempty(miss), f = [f newline strjoin(cellfun(@(p) [p ' = %<' p '>'], miss, 'UniformOutput', false), newline)]; end
    if ~strcmp(f, get_param(blks{k}, 'AttributesFormatString')), set_param(blks{k}, 'AttributesFormatString', f); end
end
end

function backward_to_goto(sub, frc)
% Lines whose destination lies left of their source become Goto (at the source) / From (at the
% destination); the Goto input line keeps the signal name, From output lines show it propagated.
bl = setdiff(find_system(sub, 'LookUnderMasks','all', 'SearchDepth',1, 'Type','block'), {sub});
tags = {};
for k = 1:numel(bl)
    ph = get_param(bl{k}, 'PortHandles');
    for o = 1:numel(ph.Outport)
        op = ph.Outport(o); ln = get_param(op, 'Line');
        if ln == -1, continue; end
        dst = get_param(ln, 'DstPortHandle'); dst = dst(dst > 0);
        sp = get_param(op, 'Position'); dpos = get_param(dst, 'Position');
        if iscell(dpos), dpos = cell2mat(dpos); end
        back = dpos(:,1) < sp(1);
        for f = 1:size(frc, 1)                  % forced: this source port to that input port
            if ~strcmp(frc{f,1}, sprintf('%s/%d', get_param(bl{k}, 'Name'), o)), continue; end
            dd = strsplit(frc{f,2}, '/'); dh = get_param([sub '/' dd{1}], 'PortHandles');
            back = back | dst(:) == dh.Inport(str2double(dd{2}));
        end
        if ~any(back), continue; end
        nm = get_param(ln, 'Name');
        tag = nm; if isempty(tag), tag = sprintf('%s_%d', get_param(bl{k}, 'Name'), o); end
        tag = matlab.lang.makeUniqueStrings(matlab.lang.makeValidName(tag), tags); tags{end+1} = tag; %#ok<AGROW>
        delete_line(ln);
        g = add_block('simulink/Signal Routing/Goto', [sub '/' tag '_goto'], 'GotoTag', tag, ...
            'TagVisibility', 'local', 'ShowName', 'off', 'Position', [sp(1)+30 sp(2)+22 sp(1)+90 sp(2)+40]);
        gp = get_param(g, 'PortHandles');
        h = add_line(sub, op, gp.Inport, 'autorouting', 'on');
        if ~isempty(nm), set_param(h, 'Name', nm); end
        for d = find(~back(:))', add_line(sub, op, dst(d), 'autorouting', 'on'); end
        for d = find(back(:))'
            fr = add_block('simulink/Signal Routing/From', [sub '/' tag '_from'], 'MakeNameUnique', 'on', 'GotoTag', tag, 'ShowName', 'off', ...
                'Position', [dpos(d,1)-90 dpos(d,2)-9 dpos(d,1)-30 dpos(d,2)+9]);
            fp = get_param(fr, 'PortHandles');
            add_line(sub, fp.Outport, dst(d), 'autorouting', 'on');
            set_param(fp.Outport, 'ShowPropagatedSignals', 'on');
        end
    end
end
end

function place_goto_from(sub, bl)
% after the spread: each Goto / From at the first free spot near its port (Goto below-right of the
% source port, From left of the destination port); a block's box counts with its text below it
gf = bl(ismember(get_param(bl, 'BlockType'), {'Goto','From'}));
other = setdiff(bl, gf);
box = zeros(numel(other), 4);                  % block + its name and parameter text below it
for j = 1:numel(other)
    q = get_param(other{j}, 'Position'); f = get_param(other{j}, 'AttributesFormatString');
    t = regexprep(strsplit(f, newline), '%<\w+>', 'xxxxxxxxxx'); if isempty(f), t = {}; end
    t{end+1} = get_param(other{j}, 'Name'); %#ok<AGROW>
    w = max([q(3) - q(1), 6 * max(cellfun(@numel, t))]); cx = (q(1) + q(3)) / 2;
    box(j,:) = [cx - w/2 - 5, q(2) - 5, cx + w/2 + 5, q(4) + 13 * numel(t) + 6];
end
inp = other(strcmp(get_param(other, 'BlockType'), 'Inport'));                 % MAB db_0042: inports leftmost,
xmin = -inf; if ~isempty(inp), q = cell2mat(get_param(inp, 'Position')); xmin = max(q(:,3)) + 15; end
outp = other(strcmp(get_param(other, 'BlockType'), 'Outport'));               % outports rightmost
xmax = inf; if ~isempty(outp), q = cell2mat(get_param(outp, 'Position')); xmax = min(q(:,1)) - 15; end
for k = 1:numel(gf)
    q = get_param(gf{k}, 'Position'); w = q(3) - q(1); h = q(4) - q(2);
    pc = get_param(gf{k}, 'PortConnectivity');
    if strcmp(get_param(gf{k}, 'BlockType'), 'Goto')
        sp = get_param(pc(1).SrcBlock, 'PortHandles'); pp = get_param(sp.Outport(pc(1).SrcPort + 1), 'Position');
        d0 = max(60, 7 * numel(get_param(gf{k}, 'GotoTag')) + 40);  % room for the signal label before the branch
        [dx, dy] = meshgrid(d0:40:d0 + 240, [-30:-30:-180 30:30:180]);   % above / below-right of the port
        cand = [pp(1) + dx(:), pp(2) + dy(:)];
    else
        dh = get_param(pc(end).DstBlock(1), 'PortHandles'); pp = get_param(dh.Inport(pc(end).DstPort(1) + 1), 'Position');
        [dx, dy] = meshgrid(45:40:285, -175:35:175);                  % left of the port (room for its label)
        lab = 6 * (numel(get_param(gf{k}, 'GotoTag')) + 2) + 20;      % '<tag>' label before a bend
        keep = dy(:) == 0 | dx(:) >= lab;
        cand = [pp(1) - w - dx(keep), pp(2) + dy(keep)];
        np = numel(dh.Inport); pref = (pc(end).DstPort(1) + 1 - (np + 1) / 2) / max(np - 1, 1);
    end
    cand(:,1) = min(max(cand(:,1), xmin), xmax - w);   % never outside the inport / outport columns
    if strcmp(get_param(gf{k}, 'BlockType'), 'Goto'), pref = 0; end
    % nearest first, level with the port if free; else a From for a top input above, for a bottom input below
    dyc = cand(:,2) - pp(2);
    [~, o] = sort(hypot(cand(:,1) - pp(1), dyc) + abs(dyc) / 2 - 20 * pref * sign(dyc)); cand = cand(o, :);
    r = []; 
    for c = 1:size(cand, 1)
        rc = [cand(c,1) cand(c,2) - h/2 cand(c,1) + w cand(c,2) + h/2];
        if isempty(r), r = rc; end                % fallback: the nearest candidate
        hit = rc(1) < box(:,3) & rc(3) > box(:,1) & rc(2) < box(:,4) & rc(4) > box(:,2);
        if ~any(hit), r = rc; break; end
    end
    set_param(gf{k}, 'Position', round(r)); box(end+1, :) = r + [-10 -5 10 20]; %#ok<AGROW>
end
end
