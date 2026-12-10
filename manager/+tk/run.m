function varargout = run(argv)
%RUN Run an external program. Every argument is quoted for /bin/sh (Linux only, v1), so paths
%   with spaces or quotes pass unchanged; no text is ever interpreted by the shell.
%   out = tk.run({'git', '-C', d, 'status'})          errors on a non-zero exit status
%   [status, out] = tk.run(...)                       returns the status instead
% MATLAB's LD_LIBRARY_PATH is removed (its libstdc++ is older than some tools need). system()
% runs on a terminal: stdin is /dev/null and pagers / git credential prompts are off, else
% `git diff` waits in a pager and an https remote asking for a password waits forever.
q = cellfun(@(a) ['''' strrep(char(a), '''', '''\''''') ''''], argv, 'UniformOutput', false);
[status, out] = system(['/usr/bin/env -u LD_LIBRARY_PATH PAGER=cat GIT_PAGER=cat GIT_TERMINAL_PROMPT=0 ' ...
    strjoin(q, ' ') ' < /dev/null 2>&1']);
if nargout < 2
    if status ~= 0
        error('toolkit:command', '%s failed (exit %d):\n%s', strjoin(cellstr(argv), ' '), status, strtrim(out));
    end
    varargout = {out};
else
    varargout = {status, out};
end
end
