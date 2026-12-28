# Windows virtual machine that connects to Jenkins as an agent.
# agent.sh runs it and prepares the variables.

terraform {
  required_version = ">= 1.6"
  required_providers {
    libvirt = {
      source  = "dmacvicar/libvirt"
      version = "0.9.9"
    }
  }
  # agent.sh keeps the state next to the disk, outside the repository.
  backend "local" {}
}

# The libvirt of the current user: no administrator rights, and the virtual
# machines of the system are not touched.
provider "libvirt" {
  uri = "qemu:///session"
}

variable "windows_iso" {
  description = "Windows 10 installation image"
  type        = string
}

variable "setup_iso" {
  description = "Image made by agent.sh: answers for the installation, Java, Node.js"
  type        = string
}

variable "data_dir" {
  description = "Folder that receives the disk of the virtual machine"
  type        = string
}

variable "running" {
  type    = bool
  default = true
}

variable "memory_gb" {
  type    = number
  default = 4
}

variable "cpus" {
  type    = number
  default = 2
}

resource "libvirt_pool" "agent" {
  name = "shop-windows-agent"
  type = "dir"
  target = {
    path = var.data_dir
  }
}

resource "libvirt_volume" "disk" {
  name     = "windows.qcow2"
  pool     = libvirt_pool.agent.name
  capacity = 40 * 1024 * 1024 * 1024 # The file grows only when needed
  target = {
    format = {
      type = "qcow2"
    }
  }
}

resource "libvirt_domain" "agent" {
  name        = "shop-windows-agent"
  type        = "kvm"
  memory      = var.memory_gb
  memory_unit = "GiB"
  vcpu        = var.cpus
  running     = var.running

  os = {
    type         = "hvm"
    type_arch    = "x86_64"
    type_machine = "q35"
    # The disk is empty the first time, so the installation starts from the CD.
    boot_devices = [{ dev = "hd" }, { dev = "cdrom" }]
  }

  cpu = {
    mode = "host-passthrough"
  }

  features = {
    acpi = true
    apic = {}
  }

  clock = {
    offset = "localtime"
  }

  devices = {
    # SATA and e1000e: Windows has the drivers for them.
    disks = [
      {
        device = "disk"
        driver = { name = "qemu", type = "qcow2", discard = "unmap" }
        source = { volume = { pool = libvirt_pool.agent.name, volume = libvirt_volume.disk.name } }
        target = { dev = "sda", bus = "sata" }
      },
      {
        device    = "cdrom"
        read_only = true
        driver    = { name = "qemu", type = "raw" }
        source    = { file = { file = var.windows_iso } }
        target    = { dev = "sdb", bus = "sata" }
      },
      {
        device    = "cdrom"
        read_only = true
        driver    = { name = "qemu", type = "raw" }
        source    = { file = { file = var.setup_iso } }
        target    = { dev = "sdc", bus = "sata" }
      },
    ]

    # Private network of the virtual machine. It reaches the PC, and so Jenkins,
    # at 10.0.2.2. Nothing can connect to it from outside.
    interfaces = [
      {
        source = { user = {} }
        model  = { type = "e1000e" }
      },
    ]

    graphics = [
      { vnc = { auto_port = true, listen = "127.0.0.1" } },
    ]
    videos = [
      { model = { type = "vga" } },
    ]
  }
}
