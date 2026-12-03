function [Q, ET] = timer_oracle(mode, IN, R, PT, PToff, DT, IC, SL, etMax)
%TIMER_ORACLE Expected Q and ET of a lib_timers block, written from the block definitions.
%   Inputs are the samples at the block's task steps; times are stored integers of the
%   block's time type (PT, PToff: scalar or per step; DT = TaskRate; etMax = type max).
%   R(k): the block is back in its power-up state at step k (outputs as at power-up,
%   IN(k) not evaluated). ET saturates at etMax.
%   Modes: TON TOF TP TPR TONR DEB BLINK MINONOFF, WDG (Watchdog: TON on "IN unchanged").
n = numel(IN); IN = logical(IN(:)); R = logical(R(:));
PT = int64(PT(:)) + zeros(n,1,'int64'); PToff = int64(PToff(:)) + zeros(n,1,'int64');
DT = int64(DT); etMax = int64(etMax);
if strcmp(mode,'WDG')                 % Detect Change (initial 0) -> NOT -> TON
    IN = IN == [false; IN(1:end-1)]; mode = 'TON';
end
Q = false(n,1); ET = zeros(n,1,'int64');
add = @(e) min(e + DT, etMax);
pw = true;                            % power-up / reset: initial state
for k = 1:n
    if pw || R(k)
        q = logical(IC) & any(strcmp(mode,{'DEB','MINONOFF'})); e = int64(0);
        act = false; ready = true; ph = 0; free = ~SL; fresh = true; pend = false;
        if R(k) || k == 0, Q(k) = q; ET(k) = e; pw = false; continue; end
        pw = false;
    end
    in = IN(k); prevIn = k > 1 && IN(k-1) && ~R(k-1);
    switch mode
        case 'TON'          % Q once IN has been true for PT; IN false clears Q and ET
            if in
                if act && ~q, e = add(e); end
                q = q || e >= PT(k);
            else
                q = false; e = int64(0);
            end
            act = in;
        case 'TOF'          % Q while IN, and for PT after IN falls
            if in
                q = true; e = int64(0);
            elseif q
                if prevIn, e = int64(0); else, e = add(e); end
                if e >= PT(k), q = false; end
            end
        case {'TP','TPR'}   % pulse of PT on a rising IN (TPR: a rising IN restarts it)
            if q
                e = add(e);
                if strcmp(mode,'TPR') && in && ~prevIn
                    e = int64(0); if PT(k) == 0, q = false; ready = false; end
                elseif e >= PT(k)
                    q = false; ready = ~in; if ready, e = int64(0); end
                end
            elseif ready
                if in, ready = false; e = int64(0); q = PT(k) > 0; end
            elseif ~in
                ready = true; e = int64(0);
            end
        case 'TONR'         % ET counts the steps with IN true; Q once ET >= PT, until R
            if ~q
                if act, e = add(e); end
                q = e >= PT(k) && (in || e > 0);
            end
            act = in && ~q;
        case 'DEB'          % Q takes IN's value after IN kept it for PT (rise) / PT_off (fall)
            if in ~= q
                if pend, e = add(e); else, e = int64(0); end
                if q, th = PToff(k); else, th = PT(k); end
                if e >= th, q = in; e = int64(0); pend = false; else, pend = true; end
            else
                e = int64(0); pend = false;
            end
        case 'BLINK'        % while IN: PT on, PT_off off, on first
            if ph > 0, e = add(e); end
            if ~in, ph = 0; e = int64(0);
            elseif ph == 0, ph = 1; e = int64(0);
            elseif ph == 1 && e >= PT(k), ph = 2; e = int64(0);
            elseif ph == 2 && e >= PToff(k), ph = 1; e = int64(0);
            end
            q = ph == 1;
        case 'MINONOFF'     % Q follows IN, min PT on / PT_off off; ET = time since switch
            if fresh, fresh = false; else, e = add(e); end
            if ~q && in && (free || e >= PToff(k)), q = true; e = int64(0); free = false;
            elseif q && ~in && (free || e >= PT(k)), q = false; e = int64(0); free = false;
            end
        otherwise
            error('timer_oracle: unknown mode %s', mode);
    end
    Q(k) = q; ET(k) = e;
end
end
