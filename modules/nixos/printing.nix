{ pkgs, ... }:

{
  services.printing = {
    enable = true;

    drivers = with pkgs; [ gutenprint ];
    browsed.enable = false;
  };

  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = false;
  };

  # With mDNS discovery closed off, this is the supported way to get a network
  # printer: pin it declaratively by address rather than waiting for it to
  # announce itself. USB printers are unaffected and still just work.
  #
  # hardware.printers.ensurePrinters = [{
  #   name = "office";
  #   deviceUri = "ipp://192.0.2.10/ipp/print";
  #   model = "everywhere";          # driverless IPP; no driver package needed
  # }];
}
