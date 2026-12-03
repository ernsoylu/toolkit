function k = types_test_key(nt)
%TYPES_TEST_KEY Scaling identity of a Simulink.NumericType: types with equal keys
%   generate identical arithmetic, so build_types_test tests one per key.
k = sprintf('%s_%d_%.17g_%.17g', nt.Signedness, nt.WordLength, nt.Slope, nt.Bias);
end
