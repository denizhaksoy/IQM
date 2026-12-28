# The resident component is intentionally not exposed as a complete IQM CLI
# metric until image-to-result validation has passed.
find_package(Vulkan REQUIRED COMPONENTS glslangValidator)
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/hdrvdp1/detection.glsl" AND
   NOT EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/hdrvdp2/detection_quality.glsl")
    set(IQM_HDRVDP12_METRIC 1)
    set(_vdp_shaders abs_fix band_pack cortex_coords cortex_extract cortex_filters cortex_multiply cortex_pack csf_adaptation_pack csf_coords csf_correct csf_daly csf_extract csf_interpolate csf_maxcols csf_maxfinal csf_multiply csf_pack detection global_adaptation luminance_prepare luminance_reduce luminance_reduce_final masking_extract masking_multiply masking_mutual masking_pack masking_threshold optical_extract optical_multiply optical_pack otf_coords otf_deeley pack_final pair_pack photoreceptor)
elseif(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/hdrvdp2/detection_quality.glsl" AND
       NOT EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/hdrvdp1/detection.glsl")
    set(IQM_HDRVDP12_METRIC 2)
    set(_vdp_shaders diff_mask quality_resize_axis quality_pack detection_quality
        quality_reduce extract_detection quality_accumulate sp3_upconv
        pool_prepare pool_reduce pool_ordered_layout pool_ordered_sum
        final_maps map_reduce)
else()
    message(FATAL_ERROR "HDRVDP12 resident component expects a single metric worktree")
endif()
add_library(IQM-HDRVDP12Resident STATIC src/hdrvdp_common/resident_graph.cpp)
add_library(IQM::HDRVDP12Resident ALIAS IQM-HDRVDP12Resident)
target_include_directories(IQM-HDRVDP12Resident PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_compile_features(IQM-HDRVDP12Resident PUBLIC cxx_std_20)
target_link_libraries(IQM-HDRVDP12Resident PUBLIC Vulkan::Vulkan)
if(MSVC)
    target_compile_options(IQM-HDRVDP12Resident PRIVATE /W4 /EHsc /fp:strict)
endif()
set(_vdp_runtime "${CMAKE_BINARY_DIR}/runtime/hdrvdp${IQM_HDRVDP12_METRIC}")
set(_vdp_outputs)
foreach(_vdp_shader IN LISTS _vdp_shaders)
    set(_src "${CMAKE_CURRENT_SOURCE_DIR}/shaders/hdrvdp${IQM_HDRVDP12_METRIC}/${_vdp_shader}.glsl")
    set(_dst "${_vdp_runtime}/${_vdp_shader}.spv")
    add_custom_command(OUTPUT "${_dst}"
        COMMAND ${CMAKE_COMMAND} -E make_directory "${_vdp_runtime}"
        COMMAND "${Vulkan_GLSLANG_VALIDATOR_EXECUTABLE}" -V --target-env vulkan1.2 -S comp -o "${_dst}" "${_src}"
        DEPENDS "${_src}" VERBATIM)
    list(APPEND _vdp_outputs "${_dst}")
endforeach()
if(IQM_HDRVDP12_METRIC EQUAL 2)
    foreach(_vdp_asset IN ITEMS hi0 lo0 lo b0 b1 b2 b3 mtx harmonics)
        set(_src "${CMAKE_CURRENT_SOURCE_DIR}/assets/hdrvdp2/sp3/${_vdp_asset}.bin")
        set(_dst "${_vdp_runtime}/sp3/${_vdp_asset}.bin")
        add_custom_command(OUTPUT "${_dst}"
            COMMAND ${CMAKE_COMMAND} -E make_directory "${_vdp_runtime}/sp3"
            COMMAND ${CMAKE_COMMAND} -E copy_if_different "${_src}" "${_dst}"
            DEPENDS "${_src}" VERBATIM)
        list(APPEND _vdp_outputs "${_dst}")
    endforeach()
endif()
add_custom_target(IQM-hdrvdp12-resident-runtime DEPENDS ${_vdp_outputs})
add_dependencies(IQM-HDRVDP12Resident IQM-hdrvdp12-resident-runtime)
if(TARGET IQM)
    target_link_libraries(IQM IQM::HDRVDP12Resident)
endif()
add_executable(IQM-hdrvdp12-resident-test
    tests/hdrvdp12/resident_test.cpp bin/IQM/vulkan_instance.cpp)
target_include_directories(IQM-hdrvdp12-resident-test PRIVATE bin/IQM bin/shared)
target_compile_features(IQM-hdrvdp12-resident-test PRIVATE cxx_std_20)
target_compile_definitions(IQM-hdrvdp12-resident-test PRIVATE
    VULKAN_HPP_NO_CONSTRUCTORS IQM_HDRVDP12_METRIC=${IQM_HDRVDP12_METRIC})
target_link_libraries(IQM-hdrvdp12-resident-test PRIVATE IQM::HDRVDP12Resident)
if(MSVC)
    target_compile_options(IQM-hdrvdp12-resident-test PRIVATE /EHsc /fp:strict)
endif()
set_target_properties(IQM-hdrvdp12-resident-test PROPERTIES
    RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin")
