import mainEntry from 'pkg-main';
import moduleEntry from 'pkg-module';
import indexEntry from 'pkg-index';
import scopedMain from '@scope/pkg';
import { scopedSub } from '@scope/pkg/sub';
import { label } from 'pkg-sub/lib/util';
import dirEntry from 'pkg-sub/dir';
print('pkg', mainEntry, moduleEntry, indexEntry, scopedMain, scopedSub,
  label, dirEntry);
