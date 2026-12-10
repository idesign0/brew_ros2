class Ros2Humble < Formula
  desc "ROS 2 Humble for macOS"
  homepage "https://github.com/idesign0/homebrew-ros2"

  version "26.12.10.10"

  url "https://github.com/idesign0/homebrew-ros2/releases/download/humble-#{version}/ros2-humble-macos-#{version}.tar.xz"

  sha256 "6d37652573c0c5e68b740d96e1e5b58ed70de90a97521e031aacc78054a34c09"

  # Deliberately NOT linked into HOMEBREW_PREFIX.
  #
  # The release tarball is a whole colcon install tree, so `prefix.install Dir["*"]`
  # also ships copies of programs and headers that our OWN declared dependencies
  # provide. Linking the keg makes those copies win the shared names:
  #   bin/protoc, bin/protoc-gen-upb      <- protobuf
  #   bin/check_urdf, bin/urdf_to_graphiz <- urdfdom
  #   bin/binvox2bt                       <- octomap
  #   bin/gz                              <- gz-tools
  #   include/GeographicLib/*             <- geographiclib
  #   include/benchmark/*                 <- google-benchmark
  # On a machine where `brew link --overwrite` had been run, 81 entries in
  # /opt/homebrew/bin pointed into this keg, and `protoc` could not even start
  # outside a sourced ROS environment:
  #   dyld: Library not loaded: .../libabsl_die_if_null.2601.0.0.dylib
  # because it was built against a different abseil soname than the one brew ships.
  # Reported in idesign0/ros2_macOS#8.
  #
  # Nothing is lost by not linking. setup.zsh resolves its own location
  # (COLCON_CURRENT_PREFIX) and prepends this keg's bin to PATH along with
  # AMENT_PREFIX_PATH, PYTHONPATH and the library paths, so `ros2` works with
  # /opt/homebrew/bin absent from PATH entirely. Homebrew still creates
  # opt/<name> for keg-only formulae, which is what setup.zsh and the GZ_* exports
  # below reference. The `ros2` symlink that linking provided did not even function
  # without sourcing -- it failed in importlib.
  keg_only "it ships copies of files its own dependencies also provide " \
           "(protoc, check_urdf, binvox2bt, gz, GeographicLib and benchmark " \
           "headers), and ROS 2 is used by sourcing setup.zsh rather than by linking"

  # No other Homebrew formulae at RUN time: every library the tree links, and every Qt plugin
  # and QML module it dlopens, ships inside the keg under vendor/ (ci/deploy/package_tree.py
  # in idesign0/ros2_macOS). Verified by its package-smoke workflow: 0 Homebrew formulae
  # load at run time, gz physics steps, ros_gz_bridge relays, rviz2's Qt comes from vendor/.
  # The 57 depends_on this used to carry were the BUILD machine's link set; installing them
  # only added a second copy of Qt, VTK, OpenCV, PCL... that nothing in the keg loads.
  depends_on arch: :arm64

  # The one Homebrew formula the keg runs with: since the 26.12 builds, every Python module
  # (rclpy, the rosidl_generator_py extensions, 1000+ of them) is built against and links
  # Homebrew python@3.11, and the console scripts' shebangs name it. It used to be the
  # hand-installed python.org 3.11 framework (idesign0/ros2_macOS#8).
  depends_on "python@3.11"

  # Vendored dylibs keep their @rpath install names where the header has no room for
  # the absolute one (the committed boost-1.89 build); without this, brew's relocation
  # aborts the install with MachO::HeaderPadError. Every other dylib already carries
  # the ID brew would set.
  preserve_rpath

  # Homebrew's cleaner deletes every .la file in a keg. GraphicsMagick (vendored for
  # nav2 map_server and others) loads each image coder through its .la via libltdl
  # (vendor/lib/GraphicsMagick/modules-Q16/coders/pnm.la ...); without them it reports
  # "No decode delegate for this image format" and map_server cannot read a .pgm map.
  skip_clean :la

  def install
      prefix.install Dir["*"]
  end

  def caveats
    <<~EOS
      This formula is keg-only, so it is not symlinked into #{HOMEBREW_PREFIX}.
      That is expected -- do NOT run `brew link --overwrite`; it would hand
      protoc, check_urdf, binvox2bt and gz to this keg system-wide.
      If you linked it previously, undo that once with:
        brew unlink #{name}

      Add to ~/.zshrc (in this order), then open a new terminal:

        # Homebrew python@3.11 as python3/pip3 (ros2, colcon)
        export PATH="#{Formula["python@3.11"].opt_libexec}/bin:$PATH"

        # ROS 2 Humble
        source #{opt_prefix}/setup.zsh

        # colcon tab completion (after the source line)
        autoload bashcompinit && bashcompinit
        eval "$(register-python-argcomplete colcon)"

        # Cyclone DDS, the most reliable middleware for big launches (Nav2, MoveIt)
        export RMW_IMPLEMENTATION=rmw_cyclonedds_cpp
        # all nodes on this Mac: loopback
        export CYCLONEDDS_URI='<CycloneDDS><Domain><General><Interfaces><NetworkInterface name="lo0" multicast="true"/></Interfaces></General><Discovery><ParticipantIndex>none</ParticipantIndex></Discovery></Domain></CycloneDDS>'
        # nodes on other machines too: use your network interface instead of lo0
        # (find it with: route get default | grep interface), e.g. en0:
        # export CYCLONEDDS_URI='<CycloneDDS><Domain><General><Interfaces><NetworkInterface name="en0" multicast="true"/></Interfaces></General><Discovery><ParticipantIndex>none</ParticipantIndex></Discovery></Domain></CycloneDDS>'
        # do not combine with ROS_LOCALHOST_ONLY=1

      Required Python dependencies (install once, into Homebrew's python@3.11):
        python3.11 -m pip install --break-system-packages empy==3.3.4 lark==1.1.1 catkin_pkg netifaces osrf-pycommon PyYAML packaging psutil typeguard jinja2 lxml numpy argcomplete typing_extensions transforms3d

      Gazebo needs no extra exports: setup.zsh sets the plugin, resource and install-prefix
      paths for the gz copy inside this keg. Exports from older caveats (GZ_SIM_*_PATH,
      GZ_CONFIG_PATH, QML2_IMPORT_PATH, ...) point at a second gz copy -- remove them.

      Building your own packages needs cmake ninja pkgconf (brew install ...) and
      whatever headers find_package() reports missing; nothing is needed just to run ROS 2.
    EOS
  end
end
