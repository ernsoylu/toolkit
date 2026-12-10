# Tests

`buildtool check` runs every test in this folder (`runtests`, subfolders included).

A module test: create a Simulink Test harness for `modules/<module>/<module>.slx`
(`sltest.harness.create`), drive its inports with the input you expect and compare the outputs
with a baseline or an independent MATLAB oracle, in a test file here (`matlab.unittest` or a
`.mldatx` test file).
