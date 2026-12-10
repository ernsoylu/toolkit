function fail_point(tag)
%FAIL_POINT Test hook: error after the write step TAG when TOOLKIT_FAIL_AT names it, so the
%   tests can prove that a transaction restores the previous state after any write step.
if strcmp(getenv('TOOLKIT_FAIL_AT'), tag)
    error('toolkit:injected', 'Injected failure after %s.', tag);
end
end
