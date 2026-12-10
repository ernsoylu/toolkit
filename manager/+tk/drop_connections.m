function c = drop_connections(c, uses, what, cascade)
%DROP_CONNECTIONS Remove the connections with an endpoint for which USES(endpoint) is true; without
%   CASCADE refuse (toolkit:inUse) and list them.
hit = cellfun(@(x) uses(x.producer) || uses(x.consumer), c);
if any(hit) && ~cascade
    l = cellfun(@(x) sprintf('  %s -> %s', x.producer, x.consumer), c(hit), 'UniformOutput', false);
    error('toolkit:inUse', '%s is used by these connections (Cascade true removes them too):\n%s', ...
        what, strjoin(l, newline));
end
c(hit) = [];
end
