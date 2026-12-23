(use-modules (gnu)
             (gnu system accounts)
             (srfi srfi-1))
(use-service-modules networking ssh)
(use-package-modules admin base bash guile package-management ssh)

;; Grupos exigidos pelo paranoid networking do Android (kernels <= 4.14)
(define %android-groups
  (list (user-group (name "aid_inet")      (id 3003) (system? #t))
        (user-group (name "aid_net_raw")   (id 3004) (system? #t))
        (user-group (name "aid_net_admin") (id 3005) (system? #t))))

;; Wrapper persistente em /sbin/init para resolver sempre a geração atual
(define %droidspaces-init
  (program-file
   "droidspaces-init"
   #~(begin
       (setenv "HOME" "/root")
       (let* ((system (canonicalize-path "/var/guix/profiles/system"))
              (guile  (string-append system "/profile/bin/guile"))
              (boot   (string-append system "/boot")))
         (setenv "GUIX_NEW_SYSTEM" system)
         (execl guile "guile" "--no-auto-compile" boot)))))

(operating-system
  (host-name "guix-droidspaces")
  (timezone "America/Sao_Paulo")
  (locale "pt_BR.utf8")

  ;; Container usa o kernel do Android
  (kernel hello)
  (firmware '())
  (initrd-modules '())

  ;; Bootloader dummy
  (bootloader (bootloader-configuration
                (bootloader grub-bootloader)
                (targets '("/dev/null"))))

  ;; RootFS dummy para não travar no boot nem depender de label de disco
  (file-systems (list (file-system
                        (device "/dev/null")
                        (mount-point "/")
                        (type "dummy")
                        (mount-may-fail? #t))))

  ;; Remove serviços de bare-metal/firmware que falham em /proc e /sys somente leitura
  (essential-services
   (modify-services (operating-system-default-essential-services this-operating-system)
     (delete firmware-service-type)
     (delete (service-kind %linux-bare-metal-service))))

  (groups (append %android-groups %base-groups))

  (users (cons* (user-account
                  (inherit %root-account)
                  (supplementary-groups '("aid_inet" "aid_net_raw" "aid_net_admin")))
                (user-account
                  (name "guix")
                  (group "users")
                  (supplementary-groups '("wheel" "audio" "video"
                                          "aid_inet" "aid_net_raw" "aid_net_admin")))
                (remove (lambda (u) (string=? (user-account-name u) "root"))
                        %base-user-accounts)))

  (packages (append (list guix
                          guile-3.0
                          bash
                          coreutils
                          sudo)
                    %base-packages))

  (services (list (service static-networking-service-type
                           (list %loopback-static-networking))
                  (service dhcpcd-service-type)
                  (service syslog-service-type)
                  (service guix-service-type)
                  (service udev-service-type
                           (udev-configuration (rules '())))
                  (service special-files-service-type
                           `(("/sbin/init" ,%droidspaces-init)
                             ("/bin/sh" ,(file-append bash "/bin/sh"))
                             ("/usr/bin/env" ,(file-append coreutils "/bin/env"))))
                  (service openssh-service-type
                           (openssh-configuration
                             (openssh openssh-sans-x)
                             (permit-root-login 'prohibit-password))))))
