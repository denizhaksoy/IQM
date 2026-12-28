# Native IQM CLI integration, available also in the resident-only delivery build.
if(NOT TARGET IQM)
    add_executable(IQM bin/IQM/main.cpp bin/IQM/args.cpp
        bin/IQM/vulkan_instance.cpp bin/shared/methods.cpp)
    target_compile_definitions(IQM PRIVATE IQM_HDRVDP12_CLI_ONLY=1 VULKAN_HPP_NO_CONSTRUCTORS)
    set_target_properties(IQM PROPERTIES RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin")
endif()
target_sources(IQM PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/bin/IQM/hdrvdp12_cli.cpp")
target_include_directories(IQM PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/include"
    "${CMAKE_CURRENT_SOURCE_DIR}/bin/IQM" "${CMAKE_CURRENT_SOURCE_DIR}/bin/shared")
target_compile_features(IQM PRIVATE cxx_std_20)
target_compile_definitions(IQM PRIVATE IQM_HDRVDP12_CLI_METRIC=${IQM_HDRVDP12_METRIC})
target_link_libraries(IQM IQM::HDRVDP12Resident)
if(MSVC)
    set_property(SOURCE "${CMAKE_CURRENT_SOURCE_DIR}/bin/IQM/hdrvdp12_cli.cpp"
      TARGET_DIRECTORY IQM APPEND PROPERTY COMPILE_OPTIONS /EHsc /fp:strict /bigobj)
endif()
if(IQM_HDRVDP12_METRIC EQUAL 1)
    if(NOT TARGET VkFFT)
        add_subdirectory(lib/VkFFT hdrvdp1_vkfft EXCLUDE_FROM_ALL)
    endif()
    target_link_libraries(IQM VkFFT Vulkan::Vulkan)
    target_include_directories(IQM PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/lib/VkFFT/vkFFT")
    set_property(SOURCE "${CMAKE_CURRENT_SOURCE_DIR}/bin/IQM/hdrvdp12_cli.cpp"
      TARGET_DIRECTORY IQM APPEND PROPERTY COMPILE_DEFINITIONS VKFFT_BACKEND=0)
    if(MSVC)
        target_link_libraries(IQM "$ENV{VULKAN_SDK}/Lib/glslang.lib"
           "$ENV{VULKAN_SDK}/Lib/SPIRV-Tools-opt.lib"
           "$ENV{VULKAN_SDK}/Lib/SPIRV-Tools.lib" "$ENV{VULKAN_SDK}/Lib/SPIRV.lib")
    endif()
endif()
