function ref = resolve_ref(ref, lsremote, src)
%RESOLVE_REF Toolkit revision for new / update from `git ls-remote <src>` output. Default: the
%   newest release tag vX.Y.Z (Q3; no fallback to a branch). An explicit Ref must be a tag or
%   branch of the source, or a commit SHA (checked at checkout).
if isempty(ref)
    tags = regexp(lsremote, 'refs/tags/(v\d+\.\d+\.\d+)$', 'tokens', 'lineanchors');
    if isempty(tags)
        error('toolkit:noReleaseTag', 'No release tag (vX.Y.Z) in %s: pass Ref <tag | branch | commit>.', src);
    end
    tags = unique(cellfun(@(c) c{1}, tags, 'UniformOutput', false));
    v = cell2mat(cellfun(@(x) sscanf(x, 'v%d.%d.%d')', tags', 'UniformOutput', false));
    [~, i] = sortrows(v, 'descend');
    ref = tags{i(1)};
elseif isempty(regexp(lsremote, ['refs/(tags|heads)/' regexptranslate('escape', ref) '$'], 'once', 'lineanchors')) ...
        && isempty(regexp(ref, '^[0-9a-f]{7,40}$', 'once'))
    error('toolkit:unknownRef', 'Ref "%s" is not a tag, branch or commit of %s.', ref, src);
end
end
