# Use the GPU Mesa in /opt/jh7110-gpu (PowerVR Vulkan, plus OpenGL and OpenGL ES through Zink)
# instead of Ubuntu's Mesa. Source this file, or start programs with: gpu-run <program>
export LD_LIBRARY_PATH=/opt/jh7110-gpu/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
export LIBGL_DRIVERS_PATH=/opt/jh7110-gpu/lib/dri
export GBM_BACKENDS_PATH=/opt/jh7110-gpu/lib/gbm
# Only the PowerVR Vulkan driver (not Ubuntu's software Vulkan)
export VK_DRIVER_FILES=/opt/jh7110-gpu/share/vulkan/icd.d/powervr_mesa_icd.riscv64.json
# Mesa lists the BXE-4-32 as not yet supported and only enables it with this variable
export PVR_I_WANT_A_BROKEN_VULKAN_DRIVER=1
# OpenGL through Zink does not need robust buffer access, and it costs about 10% on this GPU
export PVR_NO_ROBUST_BUFFER_ACCESS=1
