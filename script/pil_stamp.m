function s = pil_stamp(sdk, gcc, srcDir)
%PIL_STAMP Fingerprint of a PIL platform build: SDK commit, compiler version, MATLAB release
% and the contents of every non-.m file under srcDir (CMake files, sdkconfig, target C code).
% setup_<target>_pil rebuilds the platform when the stamp stored in its build folder differs.
[~, sv] = system(sprintf('env -u LD_LIBRARY_PATH git -C "%s" rev-parse HEAD 2>&1', sdk));
[~, gv] = system(sprintf('env -u LD_LIBRARY_PATH "%s" --version 2>&1', gcc));
f = dir(fullfile(srcDir, '**', '*')); f = f(~[f.isdir] & ~endsWith({f.name}, '.m'));
p = sort(fullfile({f.folder}, {f.name}));
txt = strjoin([{sdk, sv, strtok(gv, newline), version}, cellfun(@(x) [x newline fileread(x)], p, 'UniformOutput', false)], newline);
md = java.security.MessageDigest.getInstance('SHA-256');
s = lower(reshape(dec2hex(typecast(md.digest(unicode2native(txt, 'UTF-8')), 'uint8'))', 1, []));
end
