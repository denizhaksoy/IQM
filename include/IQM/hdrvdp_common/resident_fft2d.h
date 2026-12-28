#pragma once

#include <vulkan/vulkan.h>
#include <vkFFT.h>

#include <cstdint>
#include <limits>
#include <stdexcept>
#include <string>

namespace IQM::HDRVDP {

enum class FFTPrecision {
    Float32,
    Float64
};

class ResidentFFT2D final {
public:
    ResidentFFT2D(
        VkPhysicalDevice physicalDevice,
        VkDevice device,
        VkQueue queue,
        VkCommandPool commandPool,
        VkFence fence,
        VkBuffer buffer,
        uint32_t width,
        uint32_t height,
        FFTPrecision precision,
        uint64_t batches = 1
    )
        : physicalDevice_(physicalDevice),
          device_(device),
          queue_(queue),
          commandPool_(commandPool),
          fence_(fence),
          buffer_(buffer)
    {
        if (!width || !height || !batches) {
            throw std::invalid_argument(
                "Invalid FFT dimensions"
            );
        }

        if (buffer_ == VK_NULL_HANDLE) {
            throw std::invalid_argument(
                "Invalid FFT buffer"
            );
        }

        const uint64_t scalarBytes =
            precision == FFTPrecision::Float64
                ? sizeof(double)
                : sizeof(float);

        const uint64_t pixels =
            uint64_t(width) * uint64_t(height);

        const uint64_t maxValue =
            std::numeric_limits<uint64_t>::max();

        if (pixels > maxValue / (2 * scalarBytes)
            || batches >
                maxValue / (pixels * 2 * scalarBytes)) {
            throw std::overflow_error(
                "FFT buffer size overflow"
            );
        }

        bufferSize_ =
            pixels * 2 * scalarBytes * batches;

        VkFFTConfiguration config{};

        config.FFTdim = 2;
        config.size[0] = width;
        config.size[1] = height;

        config.numberBatches = batches;
        config.bufferNum = 1;
        config.buffer = &buffer_;
        config.bufferSize = &bufferSize_;

        config.physicalDevice = &physicalDevice_;
        config.device = &device_;
        config.queue = &queue_;
        config.commandPool = &commandPool_;
        config.fence = &fence_;

        config.performR2C = 0;
        config.doublePrecision =
            precision == FFTPrecision::Float64;

        config.normalize = 1;
        config.isCompilerInitialized = 0;


        const auto result =
            initializeVkFFT(&application_, config);

        if (result != VKFFT_SUCCESS) {
            throw std::runtime_error(
                "VkFFT initialization failed: "
                + std::to_string(int(result))
            );
        }

        initialized_ = true;
    }

    ~ResidentFFT2D() {
        if (initialized_) {
            deleteVkFFT(&application_);
        }
    }

    ResidentFFT2D(const ResidentFFT2D&) = delete;
    ResidentFFT2D& operator=(
        const ResidentFFT2D&
    ) = delete;

    ResidentFFT2D(ResidentFFT2D&&) = delete;
    ResidentFFT2D& operator=(
        ResidentFFT2D&&
    ) = delete;

    void forward(VkCommandBuffer commandBuffer) {
        append(commandBuffer, -1);
    }

    void inverse(VkCommandBuffer commandBuffer) {
        append(commandBuffer, 1);
    }

    uint64_t bufferSize() const noexcept {
        return bufferSize_;
    }

private:
    void append(
        VkCommandBuffer commandBuffer,
        int direction
    ) {
        VkFFTLaunchParams params{};

        params.commandBuffer = &commandBuffer;
        params.buffer = &buffer_;

        const auto result =
            VkFFTAppend(
                &application_,
                direction,
                &params
            );

        if (result != VKFFT_SUCCESS) {
            throw std::runtime_error(
                "VkFFT dispatch failed: "
                + std::to_string(int(result))
            );
        }
    }

    VkPhysicalDevice physicalDevice_;
    VkDevice device_;
    VkQueue queue_;
    VkCommandPool commandPool_;
    VkFence fence_;
    VkBuffer buffer_;

    uint64_t bufferSize_ = 0;

    VkFFTApplication application_{};

    bool initialized_ = false;
};

} // namespace IQM::HDRVDP