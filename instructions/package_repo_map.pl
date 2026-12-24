# Package inputs used to limit source repository checkouts.
# Keep this file declarative: source_repos lists repositories that build.pl
# must check out before the selected package's bundling script runs.
@ENTRIES = (
   {
      package => "zimbra-apache",
      source_repos => {
         "zm-aspell" => [
            "conf/httpd.conf",
            "conf/php.ini",
         ],
      },
      packaging_files => [
         "instructions/bundling-scripts/zimbra-apache.sh",
         "instructions/bundling-scripts/utils.sh",
         "rpmconf/Spec/zimbra-apache.deb",
         "rpmconf/Spec/zimbra-apache.spec",
      ],
      package_dependencies => [],
   },
);
