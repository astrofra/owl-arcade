# lib/ from https://github.com/fragglet/lhasa/releases/tag/v0.6.0 (ISC)
# lhasa-0.6.0.tar.gz SHA-256 9840154367f73e9d9c3196f944a121ab4d398d84e921c8fe8fca8a931274aed7
add_library(lhasa STATIC
    crc16.c ext_header.c lha_arch_win32.c lha_basic_reader.c lha_decoder.c
    lha_endian.c lha_file_header.c lha_input_stream.c lha_reader.c macbinary.c
    null_decoder.c lh1_decoder.c lh5_decoder.c lh6_decoder.c lh7_decoder.c
    lhx_decoder.c lk7_decoder.c lz5_decoder.c lzs_decoder.c pm1_decoder.c pm2_decoder.c)
target_compile_features(lhasa PRIVATE c_std_11)
target_compile_definitions(lhasa PRIVATE _CRT_SECURE_NO_WARNINGS _CRT_NONSTDC_NO_WARNINGS)
